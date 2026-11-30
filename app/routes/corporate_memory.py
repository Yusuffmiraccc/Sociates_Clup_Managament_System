"""Authenticated Stage 09 corporate memory API."""
from datetime import date
import os
import re
import uuid
import zipfile
from io import BytesIO

import pyodbc
from flask import Blueprint, current_app, jsonify, request, session, send_file
from werkzeug.utils import secure_filename

from app.repositories.corporate_memory import CorporateMemoryRepository

memory = Blueprint("corporate_memory", __name__, url_prefix="/api/memory")
_DB_CODE = re.compile(r"\((529\d{2})\)")
_CATEGORIES = {"General", "Minutes", "Finance", "Policy", "Handover"}
_TASK_STATES = {"Open", "InProgress", "Completed", "Cancelled"}

def _repo(): return current_app.config.get("CORPORATE_MEMORY_REPOSITORY") or CorporateMemoryRepository()
def _actor():
    x = session.get("user_id")
    return x if isinstance(x, int) and not isinstance(x, bool) and x > 0 else None
def _id(x):
    try:
        n = int(x)
        return n if n > 0 and str(n) == str(x).strip() else None
    except (ValueError, TypeError): return None
def _record(x): return {k: v.isoformat() if hasattr(v, "isoformat") else str(v) if isinstance(v, uuid.UUID) else v for k, v in x.items()}
def _error(exc):
    match = _DB_CODE.search(" ".join(map(str, exc.args)))
    if match:
        code = int(match.group(1))
        return jsonify(error="İşlem için yetkiniz yok." if code in {52901,52903,52905,52909} else "Kayıt bulunamadı veya erişilemiyor." if code in {52904,52906,52910} else "İş kuralı veya kayıt çakışması nedeniyle işlem reddedildi."), 403 if code in {52901,52903,52905,52909} else 404 if code in {52904,52906,52910} else 409
    current_app.logger.exception("A09 database operation failed")
    return jsonify(error="Kurumsal hafıza işlemi tamamlanamadı."), 503
def _guard():
    if not _actor(): return jsonify(error="Bu işlem için oturum açmalısınız."), 401
    return None
def _data():
    d=request.get_json(silent=True)
    return d if isinstance(d,dict) else None
def _parse_date(v, optional=False):
    if optional and v in (None, ""): return None
    try:
        parsed=date.fromisoformat(v)
        return parsed if parsed.isoformat()==v else None
    except (ValueError,TypeError): return None
def _storage():
    path=current_app.config.get("DOCUMENT_STORAGE_PATH") or os.environ.get("SOCIETAS_DOCUMENT_STORAGE_PATH") or os.path.join(current_app.instance_path,"club_documents")
    os.makedirs(path, mode=0o700, exist_ok=True)
    return os.path.realpath(path)
def _doc_file(file):
    if not file or not file.filename: return None
    name=secure_filename(file.filename)[:255]
    if not name: return None
    raw=file.stream.read(10*1024*1024+1)
    if not raw or len(raw)>10*1024*1024: return None
    ext=os.path.splitext(name)[1].lower()
    if ext==".pdf" and raw.startswith(b"%PDF-"): return (name,raw,"application/pdf")
    if ext==".docx":
        try:
            with zipfile.ZipFile(BytesIO(raw)) as z:
                if "[Content_Types].xml" in z.namelist() and "word/document.xml" in z.namelist(): return (name,raw,"application/vnd.openxmlformats-officedocument.wordprocessingml.document")
        except (zipfile.BadZipFile, OSError): pass
    return None

@memory.get("/<kind>")
def listing(kind):
    if (e:=_guard()): return e
    names={"documents":"Documents","decisions":"Decisions","tasks":"Tasks","handovers":"Handovers"}
    club=_id(request.args.get("clubId"))
    if kind not in names or not club: return jsonify(error="Geçerli kayıt türü ve clubId gereklidir."),400
    try: return jsonify(items=[_record(r) for r in _repo().list(names[kind],club,_actor())])
    except pyodbc.Error as exc: return _error(exc)

@memory.post("/documents")
def create_document():
    if (e:=_guard()): return e
    club=_id(request.form.get("clubId")); title=request.form.get("title","").strip(); category=request.form.get("category","General"); desc=request.form.get("description") or None
    parsed=_doc_file(request.files.get("file"))
    if not club or not title or len(title)>160 or desc and len(desc)>1000 or category not in _CATEGORIES or not parsed: return jsonify(error="Belge alanları geçersiz; yalnızca imzası doğrulanan PDF/DOCX (10 MiB sınırı) kabul edilir."),400
    name,raw,mime=parsed; key=uuid.uuid4(); path=os.path.join(_storage(),str(key))
    try:
        with open(path,"xb") as f: f.write(raw)
        row=_repo().create_document(club,_actor(),title,desc,category,key,name,mime,len(raw))
        return jsonify(document=_record(row)),201
    except pyodbc.Error as exc:
        try: os.remove(path)
        except OSError: pass
        return _error(exc)
    except OSError:
        current_app.logger.exception("A09 private document storage failed")
        return jsonify(error="Belge güvenli depolamaya yazılamadı."),503

@memory.get("/documents/<int:document_id>/download")
def download_document(document_id):
    if (e:=_guard()): return e
    try: row=_repo().download(document_id,_actor())
    except pyodbc.Error as exc: return _error(exc)
    if not row: return jsonify(error="Belge bulunamadı veya erişim izniniz yok."),404
    try:
        key=str(uuid.UUID(str(row["StorageKey"])))
    except (ValueError, TypeError, AttributeError):
        current_app.logger.error("A09 document has an invalid storage key")
        return jsonify(error="Belge dosyası bulunamadı."),404
    root=_storage(); path=os.path.realpath(os.path.join(root,key))
    if os.path.commonpath((root,path))!=root or not os.path.isfile(path): return jsonify(error="Belge dosyası bulunamadı."),404
    return send_file(path, mimetype=row["MediaType"], as_attachment=True, download_name=secure_filename(row["OriginalFileName"]), max_age=0)

@memory.patch("/documents/<int:document_id>")
def update_document(document_id):
    if (e:=_guard()): return e
    d=_data() or {}; title=d.get("title"); desc=d.get("description"); category=d.get("category"); archived=d.get("archive",False)
    if title is not None and (not isinstance(title,str) or not title.strip() or len(title)>160) or desc is not None and (not isinstance(desc,str) or len(desc)>1000) or category is not None and category not in _CATEGORIES or not isinstance(archived,bool): return jsonify(error="Belge alanları geçersiz."),400
    try: return jsonify(document=_record(_repo().update_document(document_id,_actor(),title.strip() if title else None,desc,category,archived)))
    except pyodbc.Error as exc: return _error(exc)

@memory.post("/decisions")
def create_decision():
    if (e:=_guard()): return e
    d=_data(); d=d or {}; club=_id(d.get("clubId")); title=d.get("title"); detail=d.get("detail"); day=_parse_date(d.get("decisionDate")); doc=_id(d.get("documentId")) if d.get("documentId") not in (None,"") else None
    if not club or not isinstance(title,str) or not title.strip() or len(title)>160 or not isinstance(detail,str) or not detail.strip() or len(detail)>4000 or not day or d.get("documentId") not in (None,"") and doc is None or d.get("decisionNumber") is not None and (not isinstance(d["decisionNumber"],str) or len(d["decisionNumber"])>60) or d.get("meetingReference") is not None and (not isinstance(d["meetingReference"],str) or len(d["meetingReference"])>160): return jsonify(error="Karar bilgileri geçersiz."),400
    try: return jsonify(decision=_record(_repo().create_decision(club,_actor(),title.strip(),detail.strip(),day,d.get("decisionNumber"),d.get("meetingReference"),doc))),201
    except pyodbc.Error as exc: return _error(exc)

@memory.patch("/decisions/<int:decision_id>")
def update_decision(decision_id):
    if (e:=_guard()): return e
    d=_data() or {}; title=d.get("title"); detail=d.get("detail"); day=_parse_date(d.get("decisionDate"),True); archived=d.get("archive",False)
    if title is not None and (not isinstance(title,str) or not title.strip() or len(title)>160) or detail is not None and (not isinstance(detail,str) or not detail.strip() or len(detail)>4000) or d.get("decisionDate") not in (None,"") and day is None or not isinstance(archived,bool): return jsonify(error="Karar alanları geçersiz."),400
    try: return jsonify(decision=_record(_repo().update_decision(decision_id,_actor(),title.strip() if title else None,detail,day,archived)))
    except pyodbc.Error as exc: return _error(exc)

@memory.post("/tasks")
def create_task():
    if (e:=_guard()): return e
    d=_data() or {}; club=_id(d.get("clubId")); title=d.get("title"); assignee=_id(d.get("assignedToUserId")) if d.get("assignedToUserId") not in (None,"") else None; due=_parse_date(d.get("dueDate"),True); priority=d.get("priority","Normal")
    decision=_id(d.get("decisionId")) if d.get("decisionId") not in (None,"") else None
    document=_id(d.get("documentId")) if d.get("documentId") not in (None,"") else None
    if not club or not isinstance(title,str) or not title.strip() or len(title)>160 or d.get("description") is not None and (not isinstance(d["description"],str) or len(d["description"])>2000) or d.get("dueDate") not in (None,"") and due is None or priority not in {"Low","Normal","High"} or d.get("assignedToUserId") not in (None,"") and assignee is None or d.get("decisionId") not in (None,"") and decision is None or d.get("documentId") not in (None,"") and document is None: return jsonify(error="Görev bilgileri geçersiz."),400
    try: return jsonify(task=_record(_repo().create_task(club,_actor(),title.strip(),d.get("description"),assignee,due,priority,decision,document))),201
    except pyodbc.Error as exc: return _error(exc)

@memory.patch("/tasks/<int:task_id>")
def update_task(task_id):
    if (e:=_guard()): return e
    d=_data() or {}; status=d.get("status"); due=_parse_date(d.get("dueDate"),True)
    set_assignee="assignedToUserId" in d
    assignee=_id(d.get("assignedToUserId")) if d.get("assignedToUserId") not in (None,"") else None
    set_due="dueDate" in d
    if status not in _TASK_STATES or d.get("dueDate") not in (None,"") and due is None or set_assignee and d.get("assignedToUserId") not in (None,"") and assignee is None or d.get("title") is not None and (not isinstance(d["title"],str) or not d["title"].strip() or len(d["title"])>160) or d.get("description") is not None and (not isinstance(d["description"],str) or len(d["description"])>2000) or d.get("priority") is not None and d["priority"] not in {"Low","Normal","High"}: return jsonify(error="Durum veya görev alanları geçersiz."),400
    try: return jsonify(task=_record(_repo().update_task(task_id,_actor(),status,d.get("title"),d.get("description"),assignee,set_assignee,due,set_due,d.get("priority"))))
    except pyodbc.Error as exc: return _error(exc)

@memory.post("/handovers")
def create_handover():
    if (e:=_guard()): return e
    d=_data() or {}; club=_id(d.get("clubId")); out=_id(d.get("outgoingUserId")); inc=_id(d.get("incomingUserId")); title=d.get("title"); start=_parse_date(d.get("startDate"),True)
    if not club or not out or not inc or out == inc or not isinstance(title,str) or not title.strip() or len(title)>160 or d.get("notes") is not None and (not isinstance(d["notes"],str) or len(d["notes"])>4000) or d.get("startDate") not in (None,"") and start is None: return jsonify(error="Devir bilgileri geçersiz; devreden ve devralan farklı olmalıdır."),400
    try: return jsonify(handover=_record(_repo().create_handover(club,_actor(),out,inc,title.strip(),d.get("notes"),start))),201
    except pyodbc.Error as exc: return _error(exc)

@memory.post("/handovers/<int:handover_id>/links")
def link_handover(handover_id):
    if (e:=_guard()): return e
    d=_data() or {}; kind=d.get("kind"); rid=_id(d.get("recordId"))
    if kind not in {"Document","Decision","Task"} or not rid: return jsonify(error="Kayıt türü veya numarası geçersiz."),400
    try: _repo().link_handover(handover_id,_actor(),kind,rid); return jsonify(ok=True),201
    except pyodbc.Error as exc: return _error(exc)

@memory.post("/handovers/<int:handover_id>/actions")
def handover_action(handover_id):
    if (e:=_guard()): return e
    d=_data() or {}; action=d.get("action")
    try:
        if action=="confirm": row=_repo().confirm_handover(handover_id,_actor())
        elif action in {"start","complete","cancel"}: row=_repo().transition_handover(handover_id,_actor(),{"start":"InProgress","complete":"Completed","cancel":"Cancelled"}[action],_parse_date(d.get("handoverDate"),True))
        else: return jsonify(error="Devir işlemi geçersiz."),400
        return jsonify(handover=_record(row))
    except pyodbc.Error as exc: return _error(exc)

@memory.get("/handovers/<int:handover_id>")
def handover_detail(handover_id):
    if (e:=_guard()): return e
    try:
        sets=_repo().handover_detail(handover_id,_actor())
        if not sets or not sets[0]: return jsonify(error="Kayıt bulunamadı."),404
        return jsonify(handover=_record(sets[0][0]),documents=[_record(x) for x in sets[1]],decisions=[_record(x) for x in sets[2]],tasks=[_record(x) for x in sets[3]])
    except pyodbc.Error as exc: return _error(exc)
