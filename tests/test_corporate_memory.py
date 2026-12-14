import io
import os
import tempfile
import unittest
import uuid
import pyodbc

from app import create_app


class FakeMemoryRepository:
    def __init__(self): self.calls=[]; self.error=None
    def call(self,name,args,result=None):
        self.calls.append((name,args))
        if self.error: raise self.error
        return result if result is not None else {"ID":1,"StorageKey":str(uuid.uuid4()),"Title":"A09"}
    def list(self,*a): return self.call("list",a,[])
    def create_document(self,*a): return self.call("create_document",a)
    def download(self,*a): return self.call("download",a,None)
    def create_decision(self,*a): return self.call("create_decision",a)
    def create_task(self,*a): return self.call("create_task",a)
    def update_task(self,*a): return self.call("update_task",a)
    def create_handover(self,*a): return self.call("create_handover",a)
    def link_handover(self,*a): return self.call("link_handover",a)
    def transition_handover(self,*a): return self.call("transition_handover",a)
    def confirm_handover(self,*a): return self.call("confirm_handover",a)
    def handover_detail(self,*a): return self.call("handover_detail",a)


class CorporateMemoryApiTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.repo=FakeMemoryRepository()
        self.app=create_app({"TESTING":True,"SECRET_KEY":"test","CORPORATE_MEMORY_REPOSITORY":self.repo,"DOCUMENT_STORAGE_PATH":self.tmp.name})
        self.client=self.app.test_client()
    def tearDown(self): self.tmp.cleanup()
    def login(self,user=17):
        with self.client.session_transaction() as s: s["user_id"]=user;s["csrf_token"]="token"
    def mutate(self,method,path,**kwargs):
        kwargs.setdefault("headers",{})["X-CSRF-Token"]="token"
        return getattr(self.client,method)(path,**kwargs)
    def test_page_and_api_require_login(self):
        self.assertEqual(self.client.get("/club-memory").status_code,302)
        self.assertEqual(self.client.get("/api/memory/tasks?clubId=2").status_code,401)
        self.login()
        response=self.client.get("/club-memory")
        self.assertEqual(response.status_code,302)
        self.assertEqual(response.headers["Location"],"/my-club")
    def test_list_uses_valid_club_and_session_actor(self):
        self.login(27)
        self.assertEqual(self.client.get("/api/memory/tasks?clubId=5").status_code,200)
        self.assertEqual(self.repo.calls[-1],("list",("Tasks",5,27)))
        self.assertEqual(self.client.get("/api/memory/tasks?clubId=x").status_code,400)
    def test_decision_and_task_validation(self):
        self.login()
        self.assertEqual(self.mutate("post","/api/memory/decisions",json={"clubId":1,"title":"OK","detail":"D","decisionDate":"2026-02-30"}).status_code,400)
        self.assertEqual(self.mutate("post","/api/memory/tasks",json={"clubId":1,"title":"T","priority":"Critical"}).status_code,400)
        self.assertEqual(self.repo.calls,[])
    def test_task_update_passes_actor_and_status(self):
        self.login(29)
        res=self.mutate("patch","/api/memory/tasks/12",json={"status":"InProgress"})
        self.assertEqual(res.status_code,200)
        self.assertEqual(self.repo.calls[-1][1][:3],(12,29,"InProgress"))
        self.assertEqual(self.repo.calls[-1][1][6:9],(False,None,False))
    def test_handover_creation_rejects_same_party(self):
        self.login()
        result=self.mutate("post","/api/memory/handovers",json={"clubId":2,"outgoingUserId":4,"incomingUserId":4,"title":"Change"})
        self.assertEqual(result.status_code,400)
        self.assertEqual(self.repo.calls,[])
    def test_upload_accepts_signature_checked_pdf_and_uses_random_storage_name(self):
        self.login()
        resp=self.mutate("post","/api/memory/documents",data={"clubId":"3","title":"Minutes","category":"Minutes","file":(io.BytesIO(b"%PDF-1.7\nbody"),"../../minutes.pdf")},content_type="multipart/form-data")
        self.assertEqual(resp.status_code,201)
        self.assertTrue(os.listdir(self.tmp.name))
        self.assertNotEqual(os.listdir(self.tmp.name)[0],"minutes.pdf")
    def test_upload_rejects_fake_pdf_extension(self):
        self.login()
        resp=self.mutate("post","/api/memory/documents",data={"clubId":"3","title":"Bad","file":(io.BytesIO(b"not a pdf"),"bad.pdf")},content_type="multipart/form-data")
        self.assertEqual(resp.status_code,400)
        self.assertEqual(os.listdir(self.tmp.name),[])
    def test_permission_error_sanitized_and_actor_not_from_payload(self):
        self.login(31);self.repo.error=pyodbc.Error("42000","[SQL Server]Not authorized. (52903) (SQLExecDirectW)")
        resp=self.mutate("post","/api/memory/tasks",json={"clubId":2,"title":"Task","actorUserId":999})
        self.assertEqual(resp.status_code,403)
        self.assertNotIn("999",resp.get_data(as_text=True))
        self.assertEqual(self.repo.calls[-1][1][1],31)
    def test_membership_business_error_is_forbidden(self):
        self.login();self.repo.error=pyodbc.Error("42000","[SQL Server]No membership. (52901) (SQLExecDirectW)")
        response=self.client.get("/api/memory/tasks?clubId=2")
        self.assertEqual(response.status_code,403)


if __name__=="__main__": unittest.main()
