# SOCIETAS — Aşama 08 Uygulama Raporu

Tarih: 28.11.2026  
Durum: **Kısmen tamamlandı — SQL ve HTTP duman testleri geçti; A05–A07 canlı regresyonları bekliyor**

## A. Yönetici özeti

Aşama 08 için iş birliği, kulüp daveti/yanıtı, kulüp sorumluluğu, görev atama ve durum yönetimi içeren SQL Server/Flask/HTML-JavaScript uygulaması eklendi. Mutasyonlar yetki kontrolleri içeren stored procedure'lere yönlendirildi; Flask yalnızca oturumdaki kullanıcı kimliğini aktör kabul ediyor. API ve sayfa için otomatik testler yazıldı.

Yerel test ortamındaki A08 API testleri 18/18 PASS oldu. Tüm standart test keşfi 50 test çalıştırdı: 40 PASS, 10 SKIP, 0 FAIL. Canlı SQL A08 kabul betiği gerçek Docker SQL Server'da PASS oldu; geçici GUID fixture'ları temizlendi. `SocietasAppLogin` A08 prosedürlerini çalıştırabiliyor ve A08 tablolarına doğrudan SELECT/INSERT alamıyor. Güncel Flask konteyneri sağlıklı; DB hostname üzerinden bağlantı, sayfa/list API ve yetkisiz oluşturmanın DB'de reddi doğrulandı. A05–A07 canlı SQL regresyonları ve olumlu akışın tarayıcı E2E'si çalışmadı. Bu nedenle Aşama 08 henüz tamamlandı olarak işaretlenemez.

## B. Başlangıç durumu

- Flask uygulaması `app:create_app()` factory'siyle kuruluyor; CSRF koruması, cookie oturumu ve mevcut kimlik doğrulama kullanılıyor.
- Mevcut API modülleri `app/routes` ve `app/repositories` altında. SQL bağlantısı `SOCIETAS_DB_CONNECTION` üzerinden ve uygulama kimliğiyle kuruluyor.
- Önceden incelenen şemada `Users`, `Roles`, `UserRoles`, `Clubs`, `ClubMemberships` ve `Events` bulunuyor. Üyelik temsilciliği `ClubMemberships.MembershipType='Representative'`, rol adı `Club Representative`, aktiflik alanlarıyla belirleniyor. Etkinlik-kulüp ilişkisi `Events.EventID`, `Events.ClubID` üzerinden.
- Projede önceden A08 tablosu/endpoint'i görülmedi. Kodda arama sırasında mevcut bir audit/log tablosu da tespit edilmedi; bu nedenle yeni audit sistemi kapsam dışı bırakıldı.
- Başlangıçta A08'e özgü bir sayfa, API veya SQL nesnesi yoktu.
- Bu çalışma başlamadan çalışma ağacında başka A05–A07 ve Docker dosyaları da untracked/değiştirilmiş görünüyordu. Bunlar korunmuştur; rapor bu önceki dosyaları bu turun değişikliği olarak sunmaz.

## C. Gereksinim–uygulama eşleştirmesi

| Gereksinim | Uygulandığı yer | Yöntem | Doğrulama | Durum |
|---|---|---|---|---|
| İş birliği kaydı oluşturma | `usp_Collaboration_Create`, POST `/api/collaborations` | Temsilci üyeliği/rolü, etkinlik sahipliği, transaction | Canlı SQL olumlu ve yetkisiz oluşturma; API birim testi | PASS SQL |
| Kulüp daveti ve mükerrer engeli | `usp_Collaboration_Invite`, `PK_CollaborationClubs` | Başlatan kulüp temsili, aktif hedef kulüp, birleşik anahtar | Canlı SQL olumlu, duplicate ve geçersiz kulüp | PASS SQL |
| Davete kabul/ret | `usp_Collaboration_Respond` | Davetli kulübün temsilcisi, Pending'den tek yanıt, transaction ve kilit | Canlı SQL kabul/ret, yetkisiz ve ikinci yanıt | PASS SQL |
| Sorumlulukları saklama/gösterme | `CollaborationClubs.Responsibility`, clubs prosedürü | Kulüp-birlik ilişkisi üzerinde metin | API/arayüz statik testleri | Kısmi |
| Görev oluşturma/atama | `usp_Collaboration_Task_Create`, trigger | Atanan kulüp kabul edilmiş olmalı; temsilci yetkisi | Canlı SQL prosedür reddi ve trigger doğrudan reddi | PASS SQL |
| Görev durum takibi | `usp_Collaboration_Task_Update` | İzinli geçişler, yetkili temsilci, transaction ve satır kilidi | Canlı SQL invalid state/unauthorized ve geçerli geçişler | PASS SQL |
| İlişkili etkinlik | `RelatedEventID`, FK ve oluşturma kontrolü | Yalnızca başlatan kulübe ait etkinliğe bağlanma; detayda etkinlik başlığı | Canlı SQL sahip etkinlik kabulü ve başka kulüp event reddi | PASS SQL |
| Kulüp sınırı/yetki | A08 stored procedure'leri ve listeleme SP'leri | UserID yalnızca Flask oturumundan; SQL her korumalı değişiklikte rol/üyelik denetler; okumalar kulüp üyeliğiyle sınırlı | Canlı SQL uygulama principal testi ve canlı API 403 | PASS (belirtilen kapsamda) |
| Veritabanı bütünlüğü | A08 tabloları/trigger | PK, FK, CHECK ve kabul edilmiş kulüp trigger'ı | Canlı FK ve trigger reddi; test sonrası fixture sayımı sıfır | PASS SQL |
| Mevcut sistem regresyonu | `unittest discover` | Mevcut standart test keşfi | 40 PASS / 10 SKIP | Kısmi |

## D. Veritabanı tasarımı

Yeni SQL betiği `database/schema/08_collaborations.sql` SQL Server 2016 uyumluluğu hedefiyle yazıldı ve Docker SQL Server 2025 `Societas` üzerinde uygulanıp çalıştı. Başlangıçta gerekli temel tabloları kontrol eder; eksikler varsa `THROW` ile durur. DROP/DELETE/TRUNCATE veya veritabanı sıfırlama komutu içermez. Migration öncesi yedek alındı ve `RESTORE VERIFYONLY WITH CHECKSUM` ile doğrulandı.

| Tablo | Temel sütunlar ve ilişkiler |
|---|---|
| `dbo.Collaborations` | `CollaborationID INT IDENTITY` PK; `Title NVARCHAR(160)`, `Description NVARCHAR(2000)`, `CreatedByClubID`, `CreatedByUserID`, nullable `RelatedEventID`, `Status`, `CreatedAt`, `UpdatedAt`. Clubs, Users, Events FK; başlık ve status CHECK. |
| `dbo.CollaborationClubs` | Birleşik `(CollaborationID, ClubID)` PK; `InvitationStatus`, `Responsibility`, `InvitedByUserID`, `InvitedAt`, `RespondedAt`, `ResponseNote`. İki FK ve pending/response timestamp tutarlılık CHECK'i. |
| `dbo.CollaborationTasks` | `CollaborationTaskID INT IDENTITY` PK; `CollaborationID`, `AssignedClubID`, başlık/açıklama, status, due date, creator ve timestamps. `(CollaborationID, AssignedClubID)` FK'si katılım tablosuna, `CreatedByUserID` Users'a bağlı. Başlık/status CHECK. |

İndeksler: `IX_CollaborationClubs_Club_Status` kulüp davet/listelerini, `IX_CollaborationTasks_Collab_Status` iş birliği görev/durum/tarih sıralamasını destekler. `trg_CollaborationTasks_RequireAcceptedClub` INSERT/UPDATE işlemlerinde kabul edilmiş kulüp şartını kilitleyerek doğrular. Create/Respond/SetStatus/Task_Update prosedürleri çok adımlı değişikliklerde transaction ve hata halinde rollback kullanır. Task_Update satır geçişini `UPDLOCK,HOLDLOCK` ile seri hâle getirir.

Uygulama yetkileri için `database/security/08_collaboration_app_permissions.sql`, `SocietasAppRole`'a yalnızca A08 prosedürleri üzerinde `EXECUTE` verir. A08 tablolarına doğrudan tablo SELECT/DML izni eklemez. Betik uygulandı; `EXECUTE AS USER='SocietasAppLogin'` testinde prosedür EXECUTE izni 1, tablo SELECT/INSERT izni 0 döndü.

## E. Backend ve frontend

Yeni `/api/collaborations` uçları:

- `GET /api/collaborations`, `GET /clubs`, `GET /invitations`
- `POST /api/collaborations`
- `GET /<id>` (yetkili iş birliği ayrıntısı, kulüpler ve görevler)
- `POST /<id>/invites`
- `POST /<id>/invitations/<clubId>/respond`
- `POST /<id>/tasks`
- `PATCH /tasks/<taskId>`
- `PATCH /<id>/status`

Repository sorguları parametreli `EXEC dbo.usp_...` çağrılarıdır. API CSRF ve oturum denetiminden geçer; istemciden gelen user ID/rol kullanılmaz. Girdi doğrulaması başlık, açıklama, ID, davet kararı, durum ve ISO tarihini kapsar. SQL iş kuralları kullanıcıya kontrollü 4xx yanıtlarına dönüştürülür; beklenmeyen DB hataları bağlantı ayrıntıları olmadan 503 döndürür.

`/collaborations` ekranında iş birliği açma, davet yanıtlama, kulüp/sorumluluk ve görev görüntüleme, görev oluşturma, görev durumu değiştirme ve iş birliğini kapatma bulunur. HTML metinleri JS tarafında `textContent` ile yazılır. Buton kısıtları kolaylık içindir; güvenlik SQL prosedürlerinde uygulanır. Finance/participants sayfalarına ekran bağlantısı eklendi.

## F. İş kuralları

| Kural | Güvence noktası | Test durumu |
|---|---|---|
| Oluşturma yalnızca aktif, temsilci rolündeki kullanıcının kendi kulübünden | `usp_Collaboration_Create` | Canlı SQL yetkili create PASS; yetkisiz actor reddi PASS |
| Davet hedef kulübü aktif olmalı ve tekrar eklenmemeli | SQL prosedürü + birleşik PK | Canlı SQL active club, non-existent club ve duplicate testleri PASS |
| Yanıtı yalnızca davetli kulüp temsilcisi verebilir; davet bir kez yanıtlanır | `usp_Collaboration_Respond`, transaction/UPDLOCK | Canlı SQL kabul, ret, outsider ve ikinci yanıt reddi PASS |
| Görev kabul edilmiş kulübe atanmalı | Prosedür kontrolü + DB trigger/FK | Canlı SQL procedure ve trigger reddi PASS |
| Başka kulüp kayıtlarını yetkisiz değiştirme engellenir | Her SQL mutasyonunda aktif temsilcilik kontrolü | Canlı SQL outsider update/create reddi PASS; API canlı 403 PASS |
| Davet/task mutasyonları kapalı iş birliğinde engellenir | SQL prosedür status kontrolleri | Canlı SQL closed collaboration invite reddi PASS |
| Görev durumları yalnızca tanımlı akışta ilerler | `usp_Collaboration_Task_Update` | Canlı SQL invalid state reddi ve geçerli ilerleme PASS |
| İlişkisel bütünlük ve çok tablolı tutarlılık | FK/CHECK/transaction | Canlı SQL FK/trigger testleri PASS; tüm hata rollback dalları ayrı test edilmedi |

## G. Test sonuçları

Çalıştırılan komutlar:

```text
.\.venv\Scripts\python.exe -m unittest tests.test_collaborations -v
Ran 18 tests — OK (18 PASS, 0 FAIL, 0 SKIP)

.\.venv\Scripts\python.exe -m compileall -q app tests/test_collaborations.py
PASS (exit 0)

node --check app/static/js/collaborations.js
PASS (exit 0)

.\.venv\Scripts\python.exe -m unittest discover -s tests -v
Ran 50 tests — OK (40 PASS, 0 FAIL, 10 SKIP)

docker cp database/schema/08_collaborations.sql <db-container>:/tmp/08_collaborations.sql
docker exec <db-container> bash -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -i /tmp/08_collaborations.sql'
PASS (schema installed; SA secret remained inside SQL container environment)

docker cp database/security/08_collaboration_app_permissions.sql <db-container>:/tmp/08_collaboration_app_permissions.sql
docker exec <db-container> bash -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -i /tmp/08_collaboration_app_permissions.sql'
PASS

docker cp database/tests/08_verify_collaborations.sql <db-container>:/tmp/08_verify_collaborations.sql
docker exec <db-container> bash -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -i /tmp/08_verify_collaborations.sql'
PASS A08-SQL-01

docker compose up -d --build web
PASS (new Flask image built and web became healthy)
```

18 A08 birim testi oturum gereksinimini, CSRF, oturum aktörünün kullanılması, payload/tarih doğrulaması, davet/yanıt çağrıları, görev akışı payload'ı, status kapatma, güvenli DB hata yanıtı ve ekran erişimini kapsar. Ayrıca `database/tests/08_verify_collaborations.sql` gerçek SQL Server'da bir kez çalıştırıldı ve **PASS** verdi. SQL denemesi geçici, UUID etiketli kullanıcı/kulüp/etkinlikler oluşturup başarı/ret/duplicate/FK/trigger/state geçişi/least privilege kontrollerini uyguladı; betik yalnız kendi etiketli kayıtlarını sildi.

Canlı SQL kabul sonucu: `PASS A08-SQL-01` — iş birliği oluşturma (yetkili/yetkisiz), creator kulüp kendi etkinliği bağlantısı ve başka kulüp etkinliğinin reddi, davet ve duplicate engeli, var olmayan kulüp reddi, davet yanıtı yetkisi ve tek yanıt, kabul edilen kulübe görev, kabul edilmeyene görev reddi, trigger ile doğrudan uygunsuz atama reddi, FK ihlalinin reddi, görev durum geçişleri/yetkisiz güncelleme, yalnız başlatan temsilcinin kapatma yetkisi ve kapalı iş birliğine davet reddi. SQL script çıktısı temizleme sonrasında üç A08 tablosunda 0 satır, A08 test etiketiyle Users/Clubs/Events tablosunda 0 satır gösterdi.

Test geliştirme sırasında iki deneme başarısız oldu ve düzeltildi: ilk SQL script denemesinde T-SQL `DECLARE`/`IF EXISTS` yazımı nedeniyle syntax hatası oluştu (Msg 102); sonraki denemede trigger testinin app principal altında doğrudan INSERT yapması izin hatası verdi (Msg 229) ve hata yeniden fırlatma biçimi Msg 35100 üretti. İlk deneme fixture oluşturmadan durdu; ikinci deneme fixture cleanup yolunu çalıştırdı. Test script'i direct trigger/FK kontrollerini yetkili test harness bağlamına taşıyacak ve SQL error numarasını güvenli raporlayacak biçimde düzeltildikten sonra PASS oldu. Son temizlik sorguları etiketli fixture sayılarının sıfır olduğunu doğruladı.

10 SKIP: A07 canlı SQL Server test sınıfındaki 9 test ve A06 canlı finans testindeki 1 test; `SOCIETAS_RUN_SQLSERVER_TESTS=1` opt-in ve A06/A07 fixture koşulu ister. Bu aşamada A05–A07 canlı regresyon kapsamı yeniden çalıştırılmadı.

Canlı web/DB kontrolleri:

- `docker compose ps`: db `mcr.microsoft.com/mssql/server:2025-latest` ve web konteynerleri `healthy`; portlar DB `127.0.0.1:14335`, web `127.0.0.1:8080→5057`.
- Yeni Flask imajı `docker compose up -d --build web` ile kuruldu. Yalnız web konteyneri yeniden oluşturuldu; DB konteyneri ve volume korunup çalışır kaldı.
- `http://127.0.0.1:8080/login` HTTP 200; `/collaborations` anonim HTTP 302; `/api/collaborations` anonim HTTP 401.
- Web konteynerindeki Flask test-client, Compose host `db` üzerinden DB bağlantısını yaptı; authenticated A08 page/list/club APIs geçti; gerçekte bulunmayan actor ID ile collaboration POST SQL'den 403 aldı.
- Olumlu mutation akışı gerçek DB stored procedure'lerinde doğrulandı; olumlu tarayıcı/browser E2E akışı bu turda yürütülmedi.
- İlk denemede global `python.exe` WindowsApps alias'ı başlatılamadı. `.venv\Scripts\python.exe` kullanılarak testler başarıyla çalıştırıldı.

Migration öncesi yedek: `D:\SocietasMigrationBackups\Societas_pre_A08_20261128_9dcb997d2c35449cb2ca453f214ccfa3.bak` (`COPY_ONLY`, `CHECKSUM`; `RESTORE VERIFYONLY WITH CHECKSUM` PASS). SHA-256: `EA55FF6E247D2053947A836D1433E282F0EA092A1110593C7BFA4F2159366B46`.

## H. Dosya değişiklikleri

Bu turda A08 kapsamında eklenen/değiştirilen dosyalar:

**Eklendi**

- `database/schema/08_collaborations.sql` — A08 tabloları, bütünlük kontrolleri, trigger ve prosedürler.
- `database/security/08_collaboration_app_permissions.sql` — A08 için en az ayrıcalık uygulama izinleri.
- `app/repositories/collaborations.py` — SQL prosedürlerine repository erişimi.
- `app/routes/collaborations.py` — giriş doğrulamalı JSON API.
- `app/templates/collaborations.html` — A08 ekranı.
- `app/static/js/collaborations.js` — ekran işlemleri.
- `tests/test_collaborations.py` — Flask API birim testleri.
- `database/tests/08_verify_collaborations.sql` — UUID etiketli fixture kullanan canlı SQL A08 kabul testi ve güvenli cleanup.
- `docs/ASAMA_08_KULLANIM.md` — kurulum, akış ve doğrulama talimatları.
- `docs/reports/ASAMA_08_RAPORU.md` — bu rapor.

**Değiştirildi**

- `app/__init__.py` — blueprint ve oturum korumalı sayfa kaydı.
- `app/templates/finance.html`, `app/templates/participants.html` — A08 gezinme bağlantısı.

**Silindi:** Bu turda dosya silinmedi. Çalışma ağacındaki daha önceki, A08 dışı untracked/değişiklikler korunmuştur.

## I. Kurulum ve kullanım

1. `Societas` için onaylı yedek/restore prosedürünü uygulayın; test hedefi tercihen ayrı, atılabilir bir SQL Server veritabanı olmalıdır.
2. `database/schema/08_collaborations.sql` betiğini SQL Server yönetim bağlantısıyla çalıştırın.
3. `database/security/08_collaboration_app_permissions.sql` betiğini çalıştırın.
4. Uygulama bağlantısının yalnızca uygulama login'i olduğunu ve gerekli A08 `EXECUTE` izinlerinin verildiğini doğrulayın.
5. Güvenli `.env` ayarlarıyla Flask'ı başlatıp giriş yapın; `/collaborations` sayfasında akışı deneyin.
6. A08 birim ve regresyon komutlarını çalıştırın. Canlı SQL kabulü için `database/tests/08_verify_collaborations.sql` betiği benzersiz etiketli fixture/cleanup içerir; tercihen izole test DB'sinde çalıştırın.

## J. Güvenlik ve risk analizi

- Yetki kararları stored procedure'lerde aktif kullanıcı, aktif üyelik, `Representative` ve `Club Representative` rolüyle yapılır. Sadece UI gizlemesine güvenilmez.
- Sorgular pyodbc parametre bağlamasıyla çağrılır; kullanıcı girdisi SQL metnine birleştirilmez.
- Cookie oturumu imzalıdır; mutasyonlar mevcut CSRF korumasına tabidir.
- A08 uygulama rolüne doğrudan tablo DML/SELECT verilmiyor; sadece prosedür çalıştırma veriliyor.
- PK/FK/CHECK ve trigger yetim/mükerrer/uygunsuz görev atamasını sınırlar. Transaction/lock kullanımı bir kısım yarış durumunu kontrol eder.
- SQL betiği Docker `Societas` hedefinde compile edildi ve canlı test edildi. Uygulama rolü/prosedür izinleri teyit edildi; fixture temizliğinin ardından A08 test tabloları boş kaldı.
- Audit altyapısı bulunamadığı için kritik işlemler kalıcı audit tablosuna yazılmıyor. Proje ihtiyacında audit tasarımı ayrı iş olmalıdır.
- Gerçek bağlantı güvenliği, HTTP üzerinden oturum açma ve tarayıcı E2E doğrulaması yapılmadı.

## K. Proje gereksinimleriyle uyum

A08 ayrı bir sayfa/endpoint ekler ve mevcut A05–A07 tablolarını veya kurallarını değiştirmez. Sayfa Finance ve Participants ekranlarından erişilebilir. Mevcut rol sistemi ve session altyapısı kullanılır. SQL nesneleri isim olarak A08'e özgüdür; önceki A05–A07 testleri standard test keşfinde kırılmadı. Ders yönergesindeki yedi ekranın veya tüm zorunlu SP/trigger/view adetlerinin tamamlandığı iddia edilmemektedir.

## L. Sonuç ve sonraki adımlar

A08 kod, migration ve canlı SQL kabul testleri **uygulandı**; genel aşama **kısmen tamamlandı**. Gerçek DB olumlu mutation'lar stored procedure düzeyinde doğrulandı, web bağlantısı/API okuma ve yetkisiz ret doğrulandı. Başarılı mutation akışını gerçek tarayıcıda uçtan uca yürütme ve A05–A07 canlı regresyonları hâlâ eksik olduğundan A08 TAMAMLANDI değildir.

Öncelikli kalan işler:

1. A08 ekranında gerçek tarayıcı oturumuyla olumlu iş birliği oluşturma → davet → kabul → görev akışını E2E olarak tamamlayıp kanıtlayın.
2. A05–A07 canlı regresyonları için gereken kendi etiketli fixture/cleanup düzenini doğrulayın ve ayrı kapsam olarak çalıştırın.
3. A08 transaction hata/rollback ve eşzamanlılık senaryolarını ayrı canlı testlerle genişletin; bu turdaki testler paralel oturum testi değildi.
4. Ders yönergesinin kalan ekran/SQL nesnesi sayılarını ayrı kabul kriterleriyle eşleyin.

Aşama 09 — Kurumsal Hafıza ve Devir Teslim öncesinde bu A08 kabul testleri, migration/rollback belgeleri ve audit beklentisi kesinleştirilmelidir.

## M. Öğrenme ve sunum notları

Sunumda üç tablo arasındaki çoktan-çoğa ilişkiyi, birleşik anahtarla aynı kulübün iki kez eklenemediğini ve görev tablosunun kabul edilmiş kulüp ilişkisine FK ile bağlandığını gösterin. `usp_Collaboration_Create` transaction'ını, `usp_Collaboration_Respond` kilidini, görev trigger'ını ve oturum UserID'sinin SQL prosedürlerine geçirilmesini anlatın. Demo sırasında olumlu davet/kabul/görev akışının yanı sıra sahte UserID, tekrar davet, yetkisiz kulüp ve kabul edilmemiş kulübe görev atama denemelerini gösterin. Gerçek DB'de çalıştırılmayan demo senaryolarını canlı test edilmiş gibi sunmayın.

## N. Kapanış ve regresyon sonuçları — 28.11.2026

Bu bölüm, bu turdaki yeniden doğrulamaların sonucudur ve yukarıdaki eski “bekliyor/çalışmadı” notlarını günceller. Önceden var olan çalışma ağacı dosyaları korunmuştur. Bu turdaki amaçlı kod düzeltmeleri yalnızca A06 canlı testinin fixture-ID erişimini ayırmak ve A08 form sonrası DOM hatasını düzeltmek oldu.

### N.1 Tarayıcı E2E

Gerçek tarayıcıda `http://127.0.0.1:8080` (Compose host eşlemesi; `/login` ve `/collaborations`) üzerinden test hesaplarıyla şu akış yürütüldü:

1. Geçici owner hesabıyla giriş ve A08 ekranının açılması.
2. Benzersiz test kulübünden iş birliği oluşturma; iş birliği veritabanında `Open` olarak doğrulandı.
3. İkinci geçici kulübe sorumluluk metniyle davet gönderme; arayüzde `Pending` görüldü.
4. Davetli temsilcinin ayrı oturumla giriş yapması ve daveti kabul etmesi; davet arayüzden kayboldu, SQL’de `Accepted` oldu.
5. Owner oturumunda kabul eden kulübe görev atama; arayüzde görev ve atanmış kulüp göründü.
6. Görevin geçerli `Open` → `InProgress` geçişi; arayüz mesajı ve görev satırı yeni durumu gösterdi.
7. SQL doğrulaması: collaboration `Open`, invitation `Accepted`, task `InProgress`.
8. Outsider oturumunda iş birliği listesi boştu. Gerçek test hesabıyla yapılan API create girişimi HTTP `403` verdi ve SQL’de yetkisiz başlık için satır oluşmadı.

İlk tarayıcı create denemesinde API yazımı başarılı olmasına rağmen JavaScript, `await` sonrasında `event.currentTarget.reset()` çağrısı nedeniyle `Cannot read properties of null` gösterdi. `app/static/js/collaborations.js` form referansını await öncesi saklayacak şekilde düzeltildi. Web imajı yeniden kurulduktan sonra ayrı benzersiz fixture ile create formu tekrar tarayıcıda gönderildi; yeni iş birliği liste ve detay panelinde göründü, form sıfırlandı. Böylece create düzeltmesi ayrıca gerçek tarayıcıda doğrulandı.

Tarayıcı ve API senaryoları yalnızca GUID etiketli geçici kullanıcı/kulüp kayıtları kullandı. E2E sonrası beklenen adetlerle yapılan precheck `users=3, clubs=2, memberships=2, roles=2, collaborations=1, invitation rows=2, tasks=1` verdi; yalnız bu etiketli kayıtlar silindi ve her sayaç sıfırlandı. Son create-smoke fixture’ı da `1/1/1/1/1/1/0` beklenen adetleriyle temizlendi. Kullanıcı parolaları ve bağlantı sırları rapora veya komut çıktısına yazılmadı.

### N.2 Canlı A05–A07 ve A08 testleri

- **A05 canlı SQL — PASS.** `database/tests/05_verify_event_participants.sql`; geçerli kayıt/default `Registered`, geçersiz FK, duplicate, farklı katılımcılar, geçersiz status ve FK/UNIQUE/CHECK/index metadatası doğrulandı. Betik bütün eklemeleri rollback etti.
- **A06 canlı API — PASS (1/1).** Gerçek `SocietasAppLogin` bağlantısıyla bütçe oluşturma, Draft→Pending, yetkisiz onay `403`, temsilci gönderimi, finans yetkilisi onayı, ödeme `201`, kısmi ödeme `201`, kalan tutarı aşan ödeme `400`, bütçe aşımı reddi ve yetkisiz bütçe yazımının reddi doğrulandı.
- **A06 canlı SQL iş kuralları — PASS.** `06_verify_finance.sql`, `06_verify_draft_and_overrun.sql` ve `06_verify_finance_checks.sql` tamamlandı. Bütçe formülü/izolasyonu, durumlar, idempotency tekrar-kullanımı, kısmi/fazla ödeme, yetki, doğrudan SQL constraint’leri ve draft/overrun reddi geçti.
- **A06 gerçek eşzamanlı oturumlar — PASS.** İki ayrı `sqlcmd` oturumu paralel çalıştırıldı: eşzamanlı onaylarda yalnızca biri bütçeye sığdı; farklı anahtarlı 6.000 TL ödeme çiftinden yalnızca biri kabul edildi; aynı idempotency anahtarlı iki çağrı tek ödeme satırında birleşti. `06_assert_concurrency.sql` üç sonucu da PASS olarak doğruladı.
- **A07 canlı SQL — PASS (9/9).** `tests.test_asama07_live_sqlserver` için `SOCIETAS_RUN_SQLSERVER_TESTS=1` opt-in ile çalıştırıldı. K5–K10 testleri, sınıf içi gerçek paralel oturum senaryoları dahil, geçti. Test sınıfı rastgele etiketli fixture’larını cleanup etti.
- **A08 canlı SQL — PASS.** `database/tests/08_verify_collaborations.sql` yeniden çalıştı; create/ownership, invite/response, duplicate, event relation, FK/trigger, görev ve durum geçişleri, kapanış ve least-privilege kontrolleri geçti. Betik sonrası A08 tabloları boştu.
- **A08 birim/API — PASS (18/18).** `tests.test_collaborations` yeniden çalıştırıldı.
- **Standart keşif — PASS (40 PASS, 10 SKIP, 0 FAIL).** 10 SKIP, opt-in gerektiren canlı A06/A07 test sınıflarıdır; aynı testler bu turda kendi koşullarıyla ayrıca canlı olarak çalıştırıldı.

Çalıştırılan test/doğrulama komutları:

```text
.\.venv\Scripts\python.exe -m unittest tests.test_collaborations -v
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
.\.venv\Scripts\python.exe -m compileall -q app tests/test_finance_live_sqlserver.py
node --check app/static/js/collaborations.js
git diff --check
```

Canlı SQL betikleri konteynere kopyalanıp şu biçimde çalıştırıldı (parola yalnızca konteyner ortam değişkeninde kaldı):

```text
docker cp database/tests/<betik>.sql sociatesclupmanagamentsystem-db-1:/tmp/<betik>.sql
docker exec sociatesclupmanagamentsystem-db-1 bash -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -d Societas -C -b -i /tmp/<betik>.sql'
```

A06/A07 Python testleri `.venv` ile `SOCIETAS_RUN_SQLSERVER_TESTS=1` altında çalıştırıldı. A06 fixture ID’lerini okumak için ayrı `SOCIETAS_TEST_FIXTURE_CONNECTION` kullanıldı; API repository’leri `SOCIETAS_DB_CONNECTION` ile gerçek `SocietasAppLogin` üzerinden çalıştı. A07 testleri fixture oluşturma/temizleme yaptığı için ayrı test harness bağlantısı kullandı. `sa` uygulama bağlantısına atanmadı.

### N.3 Güvenlik, veri bütünlüğü ve konteyner durumu

- Runtime kimliği `SocietasAppLogin`, `SocietasAppRole` üyesi olarak doğrulandı. 12 A08 prosedürünün tamamında etkin `EXECUTE=1`.
- `dbo.Collaborations`, `dbo.CollaborationClubs`, `dbo.CollaborationTasks`, `dbo.Events` ve uygulama kimliğinin diğer incelenen tablolarında tablo düzeyinde `SELECT=0`, `INSERT=0`. A08 tablosu doğrudan DML/SELECT izni yok.
- Mevcut least-privilege düzeninde `dbo.Users` için yalnızca oturum açmanın kullandığı belirli sütunlara (`UserID`, `FullName`, `Email`, `PasswordHash`, `IsActive`) SELECT; `dbo.EventParticipants` için de uygulamanın kullandığı belirli sütunlara SELECT grant’i bulunuyor. Bunlar tablo çapında SELECT değildir; kaldırılmadı. `dbo.Events` için doğrudan SELECT yok; A06 testindeki eski fixture sorgusunun 229 hatasının nedeni buydu.
- Son etiket sayımı: A06 test kullanıcı/kulüp/etkinlikleri `0`; A07 kulüp/hol/event kayıtları `0`; A08 `Collaborations/CollaborationClubs/CollaborationTasks` `0`; A05 rollback artığı `0`.
- Son tablo sayımları: `Users=2`, `Clubs=1`, `Events=7`, `ClubBudgets=0`, `ExpenseRequests=0`, `Payments=0`, üç A08 tablosu `0`. A06 cleanup öncesi etiketli geçici dört kullanıcı/iki kulüp/iki etkinlik mevcuttu; cleanup sonrasında bu etiketli kayıtlar tamamen yok.
- `docker compose ps`: SQL Server 2025 ve web konteyneri `healthy`. HTTP `127.0.0.1:5057/login` ve Compose yayımlanmış `127.0.0.1:8080/login` ikisi de `200` döndürdü. Yalnız web imajı `docker compose up -d --build web` ile yenilendi; SQL konteyneri/volume yeniden oluşturulmadı.

### N.4 Hatalar, atlananlar ve kod değişiklikleri

Düzeltme öncesi A06 canlı API testi `setUp` aşamasında uygulama kimliğiyle `dbo.Events` SELECT için SQL Server `229` aldı. Uygulama izni genişletilmedi. `tests/test_finance_live_sqlserver.py` içine yalnız fixture ID okumalarında kullanılan `fixture_connect()` eklendi; fixture DSN verilince ayrı test bağlantısı kullanıyor, API çağrıları `connect()` ile uygulama kimliğinde kalıyor. İlk tekrar, host Python’ın Compose `db` DNS adını çözememesi nedeniyle `08001` ile girişte `503` verdi; host runner için aynı uygulama bağlantı dizesinde yalnızca sunucu adresi `127.0.0.1,14335` yapıldı ve test geçti.

Outsider API denemesinin ilk `urllib` harness’ı login aşamasında `401` aldı ve POST’a ulaşmadı; aynı geçici hesap gerçek tarayıcıda ve Flask login test-client’ında doğrulandı, API isteği `403` oldu ve SQL satır sayısı sıfır kaldı. Bu harness hatası ürün/API başarısızlığı olarak sayılmadı.

Bu turda amaçlı değişiklikler:

- `tests/test_finance_live_sqlserver.py` — fixture ID erişimini ayrı, açıkça sağlanan test bağlantısına ayırma.
- `app/static/js/collaborations.js` — collaboration/task form referansını async sınırından önce saklama.
- `docs/reports/ASAMA_08_RAPORU.md` — bu kapanış/regresyon bölümünü ekleme.

Çalışma ağacındaki önceki `.gitignore`, `requirements.txt`, Docker, A05–A08, `docs/` ve `scripts/` değişiklikleri korunmuştur; stage/commit yapılmamıştır.

### N.5 Aşama 08 kararı

**Aşama 08 tamamlandı.** Gerçek tarayıcıda create → invite → accept → task assignment → valid status transition akışı, SQL sonucu ve outsider yetkisiz denemesi doğrulandı; A05, A06, A07 ve A08 canlı/birim testleri geçti; test fixture’ları temizlendi; A08 least-privilege izinleri ve son konteyner sağlığı teyit edildi. Standart keşifte kalan 10 opt-in SKIP ayrıca canlı test edildiği için kapanış engeli değildir.

Bu tur dışındaki açık işler: A08 için ayrı transaction rollback/eşzamanlılık kabul senaryoları ve kalıcı audit beklentisi. Bunlar bu kapanış kapsamındaki doğrulanmış akışlarda kritik hata oluşturmadı.
