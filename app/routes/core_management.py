
"""A01-A04 API for club membership, event applications and resources."""

from datetime import datetime
import re

import pyodbc
from flask import Blueprint, current_app, g, jsonify, request, session

from app.repositories.core_management import CoreManagementRepository

core = Blueprint("core", __name__, url_prefix="/api")
_ERROR_CODE = re.compile(r"\((52\d{3}|50008|50009)\)")


def _repo():
    return (
        current_app.config.get("CORE_MANAGEMENT_REPOSITORY")
        or CoreManagementRepository()
    )


def _actor():
    value = session.get("user_id")
    return (
        value
        if isinstance(value, int) and not isinstance(value, bool) and value > 0
        else None
    )


def _id(value):
    try:
        parsed = int(value)
        return (
            parsed
            if parsed > 0 and str(parsed) == str(value).strip()
            else None
        )
    except (ValueError, TypeError):
        return None


def _need_actor():
    actor = _actor()
    if actor:
        return actor, None

    return None, (
        jsonify(error="Bu işlem için oturum açmalısınız."),
        401,
    )


def _body():
    value = request.get_json(silent=True)
    return value if isinstance(value, dict) else {}


def _date_time(value):
    if not isinstance(value, str):
        return None

    try:
        result = datetime.fromisoformat(value)

        if result.tzinfo is not None or result.second or result.microsecond:
            return None

        return result
    except ValueError:
        return None


def _error(error):
    raw = " ".join(str(arg) for arg in getattr(error, "args", ()))
    match = _ERROR_CODE.search(raw)

    if match:
        code = int(match.group(1))

        forbidden = {
            52311, 52314, 52316, 52318, 52321,
            52332, 52338, 52348, 52351, 52359,
            52362, 52365, 52368,
        }

        messages = {
            52320: "Oturum kullanıcısı etkin değil. Lütfen yeniden giriş yapın.",
            52331: "Etkinlik bilgileri veya başlangıç/bitiş zamanları geçersiz.",
            52333: "Seçilen etkinlik türü bulunamadı veya etkin değil.",
            52334: "Yalnızca kendi taslak etkinliğinizi düzenleyebilirsiniz.",
            52335: (
                "Taslak etkinlik bulunamadı veya "
                "bu etkinliği gönderme yetkiniz yok."
            ),
            52382: "Oturum kullanıcısı etkin değil. Lütfen yeniden giriş yapın.",
            52383: "Bu etkinlik için aktif kulüp temsilcisi yetkisi gereklidir.",
            52380: "Oturum kullanıcısı etkin değil. Lütfen yeniden giriş yapın.",
            52381: "Bu işlem için kulüp temsilcisi rolü gereklidir.",
            52386: "Yalnızca taslak etkinlik başvuruya gönderilebilir.",
            52387: "Etkinlik eşzamanlı olarak değişti. Yenileyip tekrar deneyin.",
            52388: (
                "Etkinlik başvurusu, etkinliğin başlangıç "
                "tarihinden en az 7 gün önce yapılmalıdır."
            ),
            52374: (
                "Etkinlik silinemedi. Etkinliğin iptal edildiğini "
                "ve silme yetkinizin bulunduğunu kontrol edin."
            ),
            52375: "İptal edilmiş etkinlik silinemedi.",
            52376: (
                "Etkinliğe bağlı gider talebi bulunduğu için "
                "etkinlik silinemiyor."
            ),
            52377: (
                "Etkinlik bir iş birliği kaydına bağlı olduğu "
                "için etkinlik silinemiyor."
            ),
            52312: "Kulüp adı zorunludur.",
            52313: "Güncellenecek kulüp kaydı bulunamadı.",
            52322: "Etkinlik türü adı zorunludur.",
            52323: "Güncellenecek etkinlik türü kaydı bulunamadı.",
            52340: "Aktif kullanıcı bulunamadı. Lütfen yeniden giriş yapın.",
            52341: "Aktif kullanıcı bulunamadı. Lütfen yeniden giriş yapın.",
            52342: "Etkinlik bulunamadı.",
            52343: "Etkinlik durumu veya zaman aralığı nedeniyle işlem yapılamıyor.",
            52344: "Salon bulunamadı veya aktif değil.",
            52345: "Salon kapasitesi etkinliğin beklenen katılımcı sayısı için yetersiz.",
            52346: "Etkinliğe zaten aktif bir salon tahsis edilmiş.",
            52347: "Salon aynı saat aralığında başka bir etkinliğe tahsis edilmiş.",
            52350: "Ekipman miktarı pozitif bir sayı olmalıdır.",
            52352: "Etkinlik bu ekipman tahsisi için uygun durumda değil.",
            52353: "Ekipman bulunamadı veya aktif değil.",
            52354: "Bu ekipman etkinliğe zaten tahsis edilmiş.",
            52355: "İstenen miktar kullanılabilir ekipman miktarını aşıyor.",
            52358: "Etkinlik iptal edilemiyor veya işlem yetkiniz yok.",
            52360: "Salon adı ve pozitif kapasite gereklidir.",
            52361: "Güncellenecek salon kaydı bulunamadı.",
            52363: "Ekipman bilgileri geçersiz; miktarları kontrol edin.",
            52364: "Güncellenecek ekipman kaydı bulunamadı.",
            52366: "Aktif tahsis veya katılımcı kapasitesi salon değişikliğini engelliyor.",
            52367: "Aktif ekipman tahsisi nedeniyle stok azaltılamıyor veya ekipman pasifleştirilemiyor.",
            52702: "Bu kulüp pasif durumda olduğu için etkinlik onaylanamaz.",
            52703: "Etkinlik onayı için etkinliğe ait aktif salon tahsisi gereklidir.",
            52704: "Etkinlik başlangıç zamanı bitiş zamanından önce olmalıdır.",
            50008: "Etkinlik onaylanamadı: Aktif bir salon tahsisi gereklidir.",
            50009: "Etkinlik onaylanamadı: Salon kapasitesi yetersiz. Daha büyük bir salon tahsis edin.",
        }

        if code in forbidden:
            return jsonify(
                error="Bu işlem için yetkiniz yok."
            ), 403

        if code in {52374, 52381, 52383}:
            return jsonify(error=messages[code]), 403

        if code in {52320, 52380, 52382}:
            session.clear()
            return jsonify(error=messages[code]), 401

        if code in {52331, 52333, 52312, 52322, 52360, 52363}:
            return jsonify(error=messages[code]), 400

        if code == 52334:
            return jsonify(error=messages[code]), 403

        if code in {52384, 52385}:
            return jsonify(error="Etkinlik bulunamadı veya başvuru yetkiniz yok."), 404

        if code in {52313, 52323, 52361, 52364, 52349, 52357}:
            return jsonify(error=messages[code]), 404

        if code in {52386, 52387, 52388, 52343, 52344, 52345, 52346, 52347, 52352, 52353, 52354, 52355, 52358, 52366, 52367}:
            return jsonify(error=messages[code]), 409

        if code in messages:
            return jsonify(error=messages[code]), 409

        return jsonify(
            error=(
                "Kayıt bulunamadı veya iş kuralı nedeniyle "
                "işlem reddedildi."
            )
        ), 409

    request_id = getattr(g, "audit_correlation_id", "unknown")
    current_app.logger.exception(
        "Core management database operation failed",
        extra={"endpoint": request.endpoint, "correlation_id": request_id},
    )

    return jsonify(
        error=f"Veritabanı işlemi tamamlanamadı. İstek kodu: {request_id}"
    ), 503


def _run(action, *, status=200):
    actor, failure = _need_actor()

    if failure:
        return failure

    try:
        result = action(actor)

        if isinstance(result, dict):
            return jsonify(**result), status

        return (
            jsonify(result=result)
            if result is not None
            else jsonify(ok=True)
        ), status

    except pyodbc.Error as error:
        return _error(error)


@core.get("/clubs")
def list_clubs():
    return _run(lambda actor: {"clubs": _repo().clubs(actor)})


@core.get("/my-club")
def get_my_club():
    actor, failure = _need_actor()

    if failure:
        return failure

    try:
        clubs = _repo().representative_clubs(actor)

        if not clubs:
            return jsonify(
                error="Hesabınıza bağlı aktif temsilci kulübü bulunamadı."
            ), 404

        if len(clubs) != 1:
            return jsonify(
                error=(
                    "Hesabınızda birden fazla aktif temsilci kulübü var. "
                    "Lütfen yöneticiye başvurun."
                )
            ), 409

        return jsonify(club=clubs[0])

    except pyodbc.Error as error:
        return _error(error)


def _club_payload(club_id=None):
    data = _body()
    name = data.get("clubName")
    description = data.get("description")
    advisor = data.get("advisorName")
    founded = data.get("foundedDate") or None
    active = data.get("isActive", True)

    if not isinstance(name, str) or not name.strip() or len(name.strip()) > 150:
        return None

    if description is not None and (
        not isinstance(description, str) or len(description) > 500
    ):
        return None

    if advisor is not None and (
        not isinstance(advisor, str) or len(advisor) > 150
    ):
        return None

    if not isinstance(active, bool):
        return None

    if founded:
        try:
            if datetime.strptime(founded, "%Y-%m-%d").date().isoformat() != founded:
                return None
        except (TypeError, ValueError):
            return None

    return club_id, name.strip(), description, founded, advisor, active


@core.post("/clubs")
def create_club():
    values = _club_payload()

    if values is None:
        return jsonify(error="Kulüp alanları geçersiz."), 400

    return _run(lambda actor: _repo().save_club(actor, *values), status=201)


@core.patch("/clubs/<club_id>")
def update_club(club_id):
    club_id = _id(club_id)
    values = _club_payload(club_id) if club_id else None

    if values is None:
        return jsonify(error="Kulüp numarası veya alanları geçersiz."), 400

    return _run(lambda actor: _repo().save_club(actor, *values))


@core.get("/clubs/<club_id>/members")
def list_members(club_id):
    club_id = _id(club_id)

    if not club_id:
        return jsonify(error="Geçerli kulüp numarası gerekli."), 400

    return _run(lambda actor: {"members": _repo().members(actor, club_id)})


@core.put("/clubs/<club_id>/members/<user_id>")
def save_membership(club_id, user_id):
    club_id, user_id = _id(club_id), _id(user_id)
    data = _body()
    membership_type = data.get("membershipType")
    active = data.get("isActive", True)

    if (
        not club_id
        or not user_id
        or membership_type not in {"Member", "Representative"}
        or not isinstance(active, bool)
    ):
        return jsonify(error="Üyelik alanları geçersiz."), 400

    return _run(
        lambda actor: _repo().save_membership(
            actor, club_id, user_id, membership_type, active
        )
    )


@core.get("/event-types")
def list_event_types():
    return _run(lambda actor: {"eventTypes": _repo().event_types(actor)})


@core.post("/event-types")
def create_event_type():
    data = _body()
    name = data.get("eventTypeName")
    description = data.get("description")
    active = data.get("isActive", True)

    if (
        not isinstance(name, str)
        or not name.strip()
        or len(name.strip()) > 100
        or (
            description is not None
            and (
                not isinstance(description, str)
                or len(description) > 500
            )
        )
        or not isinstance(active, bool)
    ):
        return jsonify(error="Etkinlik türü alanları geçersiz."), 400

    return _run(
        lambda actor: _repo().save_event_type(
            actor, None, name.strip(), description, active
        ),
        status=201,
    )


@core.patch("/event-types/<event_type_id>")
def update_event_type(event_type_id):
    event_type_id = _id(event_type_id)
    data = _body()
    name = data.get("eventTypeName")
    description = data.get("description")
    active = data.get("isActive", True)

    if (
        not event_type_id
        or not isinstance(name, str)
        or not name.strip()
        or len(name.strip()) > 100
        or (
            description is not None
            and (
                not isinstance(description, str)
                or len(description) > 500
            )
        )
        or not isinstance(active, bool)
    ):
        return jsonify(error="Etkinlik türü alanları geçersiz."), 400

    return _run(
        lambda actor: _repo().save_event_type(
            actor, event_type_id, name.strip(), description, active
        )
    )


@core.get("/events")
def list_events():
    return _run(lambda actor: {"events": _repo().events(actor)})


@core.get("/dashboard/events")
def list_dashboard_events():
    actor, failure = _need_actor()

    if failure:
        return failure

    try:
        clubs = _repo().representative_clubs(actor)
        if not clubs:
            return jsonify(error="Etkinlik özeti için etkin kulüp temsilciliği bulunamadı."), 404
        if len(clubs) != 1:
            return jsonify(error="Etkinlik özeti için tek bir etkin kulüp temsilciliği gerekli."), 409

        club_id = clubs[0].get("ClubID")
        if not isinstance(club_id, int) or isinstance(club_id, bool) or club_id < 1:
            return jsonify(error="Etkin kulüp bilgisi doğrulanamadı."), 503

        # The client cannot choose a club. Scope is resolved from the signed-in
        # actor's active representative membership and enforced before response.
        events = _repo().representative_dashboard_events(actor, club_id)
        return jsonify(events=events)
    except pyodbc.Error as error:
        return _error(error)


def _event_payload(event_id=None, club_id=None):
    data = _body()

    if club_id is None:
        club_id = _id(data.get("clubId"))

    event_type_id = _id(data.get("eventTypeId"))
    title = data.get("title")
    description = data.get("description")
    start = _date_time(data.get("startDateTime"))
    end = _date_time(data.get("endDateTime"))
    expected = _id(data.get("expectedParticipants"))

    if (
        not club_id
        or not event_type_id
        or not isinstance(title, str)
        or not title.strip()
        or len(title.strip()) > 160
        or (
            description is not None
            and (
                not isinstance(description, str)
                or len(description) > 2000
            )
        )
        or not start
        or not end
        or start >= end
        or not expected
    ):
        return None

    return (
        event_id,
        club_id,
        event_type_id,
        title.strip(),
        description.strip() if isinstance(description, str) else description,
        start,
        end,
        expected,
    )




@core.post("/events")
def create_event():
    actor, failure = _need_actor()

    if failure:
        return failure

    try:
        clubs = _repo().representative_clubs(actor)

        if not clubs:
            return jsonify(
                error="Hesabınıza bağlı aktif temsilci kulübü bulunamadı."
            ), 403

        if len(clubs) != 1:
            return jsonify(
                error=(
                    "Hesabınızda birden fazla aktif temsilci kulübü var. "
                    "Lütfen yöneticiye başvurun."
                )
            ), 409

        club_id = clubs[0].get("ClubID")

        if not club_id:
            return jsonify(
                error="Temsilci kulübü bilgisi geçersiz."
            ), 409

        values = _event_payload(club_id=club_id)

        if values is None:
            return jsonify(
                error="Etkinlik bilgileri veya tarih aralığı geçersiz."
            ), 400

        result = _repo().save_event(actor, *values)

        return jsonify(result=result), 201

    except pyodbc.Error as error:
        return _error(error)



@core.patch("/events/<event_id>")
def update_event(event_id):
    event_id = _id(event_id)
    values = _event_payload(event_id) if event_id else None

    if values is None:
        return jsonify(
            error="Etkinlik bilgileri veya tarih aralığı geçersiz."
        ), 400

    return _run(lambda actor: _repo().save_event(actor, *values))


@core.post("/events/<event_id>/submit")
def submit_event(event_id):
    event_id = _id(event_id)

    if event_id is None:
        return jsonify(error="Etkinlik numarası geçersiz."), 400

    return _run(lambda actor: _repo().submit_event(actor, event_id))


@core.post("/events/<event_id>/review")
def review_event(event_id):
    event_id = _id(event_id)
    data = _body()
    decision = data.get("decision")
    note = data.get("note")

    if (
        not event_id
        or decision not in {"Approved", "Rejected"}
        or (
            note is not None
            and (not isinstance(note, str) or len(note) > 1000)
        )
        or (
            decision == "Rejected"
            and (not isinstance(note, str) or not note.strip())
        )
    ):
        return jsonify(
            error="İnceleme kararı veya açıklaması geçersiz."
        ), 400

    return _run(
        lambda actor: _repo().review_event(
            actor, event_id, decision, note
        )
    )


@core.post("/events/<event_id>/cancel")
def cancel_event(event_id):
    event_id = _id(event_id)

    if not event_id:
        return jsonify(error="Etkinlik numarası geçersiz."), 400

    return _run(lambda actor: _repo().cancel_event(actor, event_id))


@core.delete("/events/<event_id>")
def delete_cancelled_event(event_id):
    event_id = _id(event_id)

    if not event_id:
        return jsonify(error="Etkinlik numarası geçersiz."), 400

    return _run(
        lambda actor: _repo().delete_cancelled_event(actor, event_id)
    )


@core.get("/resources/halls")
def list_halls():
    return _run(lambda actor: {"halls": _repo().halls(actor)})


@core.post("/resources/halls")
def save_hall():
    data = _body()
    name = data.get("hallName")
    capacity = _id(data.get("capacity"))
    location = data.get("location")
    active = data.get("isActive", True)
    hall_id = _id(data.get("hallId")) if data.get("hallId") else None

    if (
        not isinstance(name, str)
        or not name.strip()
        or len(name.strip()) > 150
        or not capacity
        or (
            location is not None
            and (
                not isinstance(location, str)
                or len(location) > 200
            )
        )
        or not isinstance(active, bool)
    ):
        return jsonify(error="Salon alanları geçersiz."), 400

    return _run(
        lambda actor: _repo().save_hall(
            actor, hall_id, name.strip(), capacity, location, active
        ),
        status=201 if hall_id is None else 200,
    )


@core.get("/resources/equipment")
def list_equipment():
    return _run(lambda actor: {"equipment": _repo().equipment(actor)})


@core.post("/resources/equipment")
def save_equipment():
    data = _body()
    name = data.get("equipmentName")
    quantity = data.get("quantity")
    out = data.get("outOfServiceQuantity", 0)
    description = data.get("description")
    active = data.get("isActive", True)
    equipment_id = _id(data.get("equipmentId")) if data.get("equipmentId") else None

    if (
        not isinstance(name, str)
        or not name.strip()
        or len(name.strip()) > 150
        or isinstance(quantity, bool)
        or not isinstance(quantity, int)
        or quantity < 0
        or isinstance(out, bool)
        or not isinstance(out, int)
        or out < 0
        or out > quantity
        or (
            description is not None
            and (
                not isinstance(description, str)
                or len(description) > 500
            )
        )
        or not isinstance(active, bool)
    ):
        return jsonify(error="Ekipman alanları geçersiz."), 400

    return _run(
        lambda actor: _repo().save_equipment(
            actor,
            equipment_id,
            name.strip(),
            quantity,
            out,
            description,
            active,
        ),
        status=201 if equipment_id is None else 200,
    )


@core.get("/resources/allocations")
def list_allocations():
    return _run(
        lambda actor: {"allocations": _repo().allocations(actor)}
    )


@core.get("/resources/equipment-allocations")
def list_equipment_allocations():
    return _run(
        lambda actor: {
            "allocations": _repo().equipment_allocations(actor)
        }
    )


@core.post("/events/<event_id>/hall")
def allocate_hall(event_id):
    event_id = _id(event_id)
    hall_id = _id(_body().get("hallId"))

    if not event_id or not hall_id:
        return jsonify(
            error="Etkinlik veya salon numarası geçersiz."
        ), 400

    return _run(
        lambda actor: _repo().allocate_hall(actor, event_id, hall_id),
        status=201,
    )


@core.delete("/events/<event_id>/hall")
def release_hall(event_id):
    event_id = _id(event_id)

    if not event_id:
        return jsonify(error="Etkinlik numarası geçersiz."), 400

    return _run(lambda actor: _repo().release_hall(actor, event_id))


@core.post("/events/<event_id>/equipment")
def allocate_equipment(event_id):
    event_id = _id(event_id)
    data = _body()
    equipment_id = _id(data.get("equipmentId"))
    quantity = data.get("quantity")

    if (
        not event_id
        or not equipment_id
        or isinstance(quantity, bool)
        or not isinstance(quantity, int)
        or quantity < 1
    ):
        return jsonify(
            error="Etkinlik, ekipman veya miktar geçersiz."
        ), 400

    return _run(
        lambda actor: _repo().allocate_equipment(
            actor, event_id, equipment_id, quantity
        ),
        status=201,
    )


@core.delete("/resources/equipment-allocations/<allocation_id>")
def release_equipment(allocation_id):
    allocation_id = _id(allocation_id)

    if not allocation_id:
        return jsonify(error="Tahsis numarası geçersiz."), 400

    return _run(
        lambda actor: _repo().release_equipment(actor, allocation_id)
    )
