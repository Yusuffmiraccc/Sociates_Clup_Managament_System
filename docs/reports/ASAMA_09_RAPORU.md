# Societas — Aşama 09: Kurumsal Hafıza ve Devir Teslim Raporu

**Rapor tarihi:** 29.11.2026
**Karar:** **KISMEN TAMAMLANDI** (önceki kapanış kaydında başarılı canlı sonuçlar bulunuyor; bu oturumdaki tekrar doğrulama altyapı erişimi olmadığı için tamamlanamadı.)

## Amaç ve mevcut mimari

A09; kulüp belgeleri, karar geçmişi, kulüp görevleri ve yönetim devir kayıtlarını mevcut Flask/pyodbc ve SQL Server stored procedure mimarisine ekler. A08 iş birliği kodu ve mevcut veri yapıları korunmuştur. A08 için geçmiş raporlarda verilen sonuçlar bu çalışmada yeniden çalıştırılmış kabul edilmemiştir; aşağıdaki regresyon sonuçları bu rapor tarihindeki komutlardan alınmıştır.

Mevcut sistemde dosya saklama altyapısı yoktu. Uygulama kimliği `SocietasAppRole` üzerinden izin alır; A08 gibi A09 çalışma zamanı işlemleri parametreli stored procedure çağrılarıyla yapılır. Oturumdaki `user_id` actor olarak kullanılır; istemci actor/rol değerleri yetkili kabul edilmez. Kulüp yazma işlemlerinde aktif kullanıcı, aktif kulüp üyeliği, `MembershipType='Representative'` ve `Club Representative` rolü SQL tarafında aranır.

## Veri modeli ve SQL değişiklikleri

`database/schema/09_corporate_memory.sql` SQL Server 2016+ için additive/idempotent migration olarak eklendi. Yedi yeni tablo oluşturur: `ClubDocuments`, `ClubDecisions`, `ClubTasks`, `ManagementHandovers`, `HandoverDocuments`, `HandoverDecisions`, `HandoverTasks`. FK, PK, UNIQUE storage key, boyut/kategori/görev/devir CHECK kısıtları ve kulüp/tarih/durum indeksleri bulunur. Mevcut Users, Clubs, ClubMemberships, Events, finans veya A08 tabloları yeniden oluşturulmadı.

13 prosedür listeler, metadata günceller/arşivler, belge indirme yetkisini denetler ve görev/devir iş akışlarını yürütür. Görev geçişleri `Open -> InProgress -> Completed` veya `Cancelled` ile sınırlıdır. Görev ataması aktif kulüp üyeliği gerektirir. Devir tamamlanması, `InProgress` durumunu, devreden ve devralan tarafın ayrı onay zamanlarını ve devir tarihini zorunlu kılar. İlişkili devir kayıtları yalnızca aynı kulübe ait belgeler/kararlar/açık görevlerle prosedür üzerinden bağlanır.

Migration öncesi yedek `database/backups/Societas_pre_A09_20261128_230728.bak` (SQL Server ilk compression denemesini Express desteklemediği için reddetti, ardından `COMPRESSION` olmadan yedek alındı) COPY_ONLY/CHECKSUM ile oluşturuldu, `RESTORE VERIFYONLY WITH CHECKSUM` doğrulaması geçti. SHA-256: `54A344A5C98813FCEEE372A9722E604F2E80D7D1C6BF085667367345FD00C99D`. Kaynak LocalDB değiştirilmedi. Yedek dosyası `.gitignore` kapsamındaki `database/backups` klasöründe tutulur.

`database/tests/09_verify_corporate_memory.sql` gerçek DB metadata kontrolünde 7 tablo ve 13 prosedür buldu; FK/PK/CHECK/UNIQUE kısıtlarını listeledi; `SocietasAppRole` üzerinde A09 tablolarına doğrudan SELECT/INSERT/UPDATE/DELETE grant olmadığını doğruladı. `database/security/09_corporate_memory_app_permissions.sql` yalnızca prosedür EXECUTE izinleri verir.

## Backend, API ve dosya güvenliği

Yeni dosyalar: `app/repositories/corporate_memory.py`, `app/routes/corporate_memory.py`. Yeni sayfa `/club-memory`; JSON/form API tabanı `/api/memory`:

- `GET /documents|decisions|tasks|handovers?clubId=...`
- `POST /documents`, `GET/PATCH /documents/<id>` (indirme alt rotası `/download`)
- `POST/PATCH /decisions[/<id>]`
- `POST /tasks`, `PATCH /tasks/<id>`
- `POST /handovers`, `GET /handovers/<id>`, `POST /handovers/<id>/links`, `POST /handovers/<id>/actions`

Yazma işlemleri oturum ve CSRF kontrolünden geçer. Yetki ve kulüp kapsamı prosedürlerde doğrulanır; API SQL ayrıntılarını hata cevabına taşımaz. Dosya yüklemesi en fazla 10 MiB, PDF imza kontrolü veya DOCX zip içeriği kontrolü ile sınırlıdır. Orijinal dosya adı `secure_filename` ile normalize edilir; depolama ismi UUID'dir. Dosyalar public/static dizin dışında `/var/lib/societas/documents` yolundaki `societas-documents` Docker named volume'ünde tutulur. İndirmede her istekte DB prosedürü üyelik kontrolü yapar. Metadata arşivlenir; dosya otomatik silinmez.

Devirde tek aktif temsilci kısıtı korunur (`UX_ClubMemberships_OneActiveRepresentativePerClub`). Devralan, devir süresince aynı kulübün aktif `Member` üyeliğine ve `Club Representative` kullanıcı rolüne sahip adaydır. İki farklı kullanıcı kendi oturumlarında onay verdikten sonra devredenin tamamlama işlemi tek SQL transaction'ında devredeni `Member`, devralanı `Representative` yapar ve devir kaydını tamamlar. Geçmiş yönetim dönemi ayrı modellenmediğinden artık aktif olmayan eski temsilcinin devir başlatması desteklenmez. A10 AuditLogs altyapısı bu aşamada yapılmadı.

## Frontend ve Docker

`app/templates/corporate_memory.html` ve `app/static/js/corporate_memory.js` mevcut modül yaklaşımına uygun tek bir ekran ekler. Belge yükleme/indirme, karar/görev/devir listeleri ve oluşturma, görev durum güncelleme, devir başlatma/onaylama/tamamlama, ilgili belge/karar/açık görevi bağlama ve devir ayrıntılarını görüntüleme arayüzü vardır. DOM'a kullanıcı içeriği `textContent` ile yazılır.

`app/__init__.py` route/page kayıtlarını ve 11 MiB istek gövdesi sınırını ekler. `Dockerfile` storage path hazırlar ve UID 10001'e verir; `compose.yaml` web servisini özel named volume'e bağlar. `docker compose build web` ve `docker compose up -d web` geçti; sadece web servisi yeniden oluşturuldu. SQL DB konteyneri/volume'ü yeniden oluşturulmadı veya silinmedi.

## Önceki kapanışta kaydedilen doğrulama sonuçları

Bu bölümdeki PASS sonuçları 29.11.2026 tarihli önceki çalıştırmanın rapor kaydıdır. Bu devam oturumunda bu canlı testler yeniden çalıştırılmış değildir. Güncel yeniden doğrulama durumu en alttaki “29.11.2026 yeniden doğrulama” bölümündedir.

| Kontrol | Sonuç | Gerçek kanıt |
|---|---|---|
| Migration ilk uygulama | PASS | Docker SQL Server 2025 `Societas` üzerinde `sqlcmd -b -i /tmp/09_corporate_memory.sql` exit 0 |
| Migration tekrar çalıştırma | PASS | Aynı migration ikinci kez çalıştı; yedi tablo korundu, indeks/prosedürler kontrol edildi |
| SQL metadata/izin kontrolü | PASS | `09_verify_corporate_memory.sql`: 7 tablo, 13 prosedür, constraint envanteri, tablo grant'i yok |
| Runtime least privilege | PASS | Web konteynerindeki gerçek `SOCIETAS_DB_CONNECTION`: doğrudan SELECT/INSERT reddedildi; prosedür actor `0` için SQL iş kuralı reddini verdi |
| A09 birim/API testleri | PASS | `python -m unittest tests.test_corporate_memory -v`: 9/9 |
| A08 regresyon | PASS | `python -m unittest tests.test_collaborations -v`: 18/18 |
| A05/A06 API birim regresyonu | PASS | `python -m unittest tests.test_participants tests.test_finance -v`: 20/20 |
| Derleme | PASS | `.venv\Scripts\python.exe -m py_compile ...` exit 0 |
| Standart keşif (kapanış) | PASS/SKIP | `python -m unittest discover -s tests -v`: 60 bulundu, 49 PASS, 11 beklenen opt-in SKIP, 0 FAIL |
| HTTP / runtime API | PASS | `/login` HTTP 200; anonim A09 API HTTP 401; gerçek DB bağlantısıyla var olmayan actor için API HTTP 403 |
| A09 veri satırları | PASS | Canlı test teardown'ı yedi tablonun test öncesi/sonrası sayımlarını eşitledi; kapanış sonrası tümü 0 satır |
| Docker Compose / web / DB | PASS | Compose config geçerli; SQL ve web healthy; web port 8080'de servis verdi; storage named volume oluşturuldu |
| Tarayıcı GUI | SKIP (kapsam dışı) | Görsel tarayıcı otomasyonu bu kapanışta çalıştırılmadı. A09 akışı çalışan Flask konteynerine ayrı cookie jar'lı HTTP oturumlarıyla (Python urllib) gönderildi; API HTTP ve SQL doğrulaması tarayıcı E2E olarak adlandırılmadı. |
| A05 canlı SQL | PASS | `database/tests/05_verify_event_participants.sql`: kayıt, CHECK/FK/UNIQUE reddi ve metadata kontrolleri geçti; tüm test satırları transaction rollback ile kaldırıldı. |
| A06 canlı finans API | PASS | 1/1 canlı test; ayrı fixture ID bağlantısı ve uygulama kimliği. Bütçe/gider, yetkisiz 403, Draft→Pending→Approved, kısmi ödeme, fazla ödeme 400 ve bütçe aşımı reddi geçti. |
| A07 canlı SQL | PASS | `tests.test_asama07_live_sqlserver`: 9/9 PASS; rastgele etiketli fixture'lar temizlendi. SQL-only harness bu test sürecinde geçici SA fixture bağlantısı kullandı; web/runtime login izinleri değiştirilmedi. |
| A09 HTTP + gerçek SQL akışı | PASS | `tests.test_corporate_memory_live_sqlserver`: 1/1 PASS; iki ayrı kimlik doğrulanmış HTTP oturumu, SQL parity, devir onayları ve cleanup doğrulandı. |

Standart keşifteki 11 SKIP'in 9'u A07, 1'i A06 ve 1'i A09 canlı opt-in testidir. Bu üç canlı grup ayrıca yukarıda belirtilen opt-in komutlarla çalıştırılıp geçti. Standart keşif bu testleri opt-in kapalı durumda SKIP olarak raporladı; SKIP'leri PASS saymadık. Sıfır FAIL oldu.

### Çalıştırılan ana komutlar

```powershell
docker compose ps
docker image inspect mcr.microsoft.com/mssql/server:2025-latest
# COPY_ONLY/CHECKSUM backup, ardından RESTORE VERIFYONLY WITH CHECKSUM (SQL Server container içinde)
docker compose config --quiet
docker compose build web
docker compose up -d web
.\.venv\Scripts\python.exe -m py_compile app\routes\corporate_memory.py app\repositories\corporate_memory.py app\__init__.py tests\test_corporate_memory.py
.\.venv\Scripts\python.exe -m unittest tests.test_corporate_memory -v
.\.venv\Scripts\python.exe -m unittest tests.test_collaborations -v
.\.venv\Scripts\python.exe -m unittest tests.test_participants tests.test_finance -v
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

SQL komutları konteynerde `/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -d Societas -i /tmp/<script>.sql` biçiminde çalıştırılmıştır; sırlar rapora veya stdout'a yazdırılmadı.

## Fixture ve veri bütünlüğü

A09 canlı kabulinde UUID etiketli iki test kulübü, üç test hesabı, belge/karar/görev/devir ve bağlantı kayıtları oluşturuldu. Test teardown'ı yalnızca bu etiketli satırları sildi, oluşturduğu UUID dosyalarını private volume içinden kaldırdı ve Users, UserRoles, ClubMemberships, Clubs, Events ve finans tablolarının test öncesi/sonrası parmak izlerini eşitledi. Yedi A09 tablosunun sayımları da başlangıca döndü. A06 setup/cleanup betikleriyle etiketli kullanıcı/kulüp/etkinlik/bütçe/gider/ödeme fixture'ları kuruldu ve silindi; kullanıcı/kulüp/etkinlik/üyelik/bütçe/gider/ödeme başlangıç sayımları sırasıyla 2/1/7/1/0/0/0 olarak geri doğrulandı. A07 rastgele etiketli kullanıcı/kulüp/salon/etkinlik/bütçe kayıtları teardown ile temizlendi; sabit tarihli A07 prefix kontrolleri 0 döndü. A05 SQL betiği kendi transaction'ını geri aldı. Gerçek hesaplar, kulüpler, etkinlikler ve mevcut private volume dosyaları silinmedi.

## Değişiklikler ve çalışma ağacı

A09 ile eklenen dosyalar:

- `database/schema/09_corporate_memory.sql`
- `database/security/09_corporate_memory_app_permissions.sql`
- `database/tests/09_verify_corporate_memory.sql`
- `app/repositories/corporate_memory.py`
- `app/routes/corporate_memory.py`
- `app/templates/corporate_memory.html`
- `app/static/js/corporate_memory.js`
- `tests/test_corporate_memory.py`
- `tests/test_corporate_memory_live_sqlserver.py` (opt-in canlı API/SQL/volume kabul testi)
- `docs/ASAMA_09_KULLANIM.md`
- `docs/reports/ASAMA_09_RAPORU.md`

Güncellenen dosyalar: `app/__init__.py`, `Dockerfile`, `compose.yaml`. Önceden var olan kullanıcı değişiklikleri ve A08 dosyaları korunmuştur. Hiçbir dosya stage edilmedi veya commit edilmedi.

## Önceki kapanışın kabul kararı ve kalan işler

A09 olumlu SQL/API iş akışı, iki ayrı kimlik doğrulanmış devir oturumu ve private-volume dosya davranışları önceki kapanışta başarılı olarak raporlanmıştır. Bu çalıştırma yeni bir kabul geçişi değildir. Aşağıdaki yeniden doğrulama engelleri çözülüp canlı senaryolar yeniden çalıştırılana kadar güncel karar **KISMEN TAMAMLANDI** olarak tutulur. Tarayıcı GUI otomasyonu önceki kapanışta da çalıştırılmamıştır. Geçmiş yönetim dönemi için ayrı temsilcilik modeli ve A10 audit logları sonraki kapsamdır.

### 29.11.2026 kapanış kanıtları

- A09 canlı test ilk tekrarında handover start HTTP 503 / SQL 1934 verdi. `sys.sql_modules` sorgusu 13 A09 prosedürünün `uses_quoted_identifier=0` olduğunu gösterdi. Migration'a `SET ANSI_NULLS ON` ve `SET QUOTED_IDENTIFIER ON` eklendi; yeniden uygulama sonrası 13/13 modül her iki bayrakla ON doğrulandı ve canlı kabul testi geçti.
- Gerçek uygulama kimliğiyle A09 doğrudan `SELECT` ve `INSERT` denemeleri SQL 229 ile reddedildi. API üzerinden prosedür işlemleri ise başarılı oldu.
- A09 canlı test sonuçları: `PASS` private volume upload ve byte-identical indirme; `PASS` invalid PDF metaverisinin oluşmaması; `PASS` karar/görev ve durum geçişleri; `PASS` ayrı devreden/devralan oturumlarıyla iki imza ve üyelik devri; `PASS` dış kullanıcı/diğer kulüp/anonim/missing-file/unknown-ID/path traversal retleri.
- A06 canlı test başarısı sonrasında sadece `database/tests/06_cleanup_finance_test_data.sql` kullanıldı. SQL başlangıç sayıları geri geldi ve A06 etiketleri 0 kaldı.
- Çalıştırılan komutlar: `python -m unittest tests.test_corporate_memory_live_sqlserver -v` (A09 opt-in env ile); `python -m unittest tests.test_finance_live_sqlserver -v` (A06 opt-in env ile); `python -m unittest tests.test_asama07_live_sqlserver -v` (A07 opt-in env ile); `python -m unittest tests.test_corporate_memory tests.test_collaborations tests.test_participants tests.test_finance -v` (47/47); `python -m unittest discover -s tests -v` (60 toplam, 49 PASS, 11 SKIP, 0 FAIL). Ek olarak `05_verify_event_participants.sql`, `06_setup_finance_test_data.sql`, `06_cleanup_finance_test_data.sql` ve `09_verify_corporate_memory.sql` çalıştırıldı.
- A09 migration, A09 canlı kabul testi ve iki A09 dokümanı güncellendi; yeni bağımlılık eklenmedi. Hiçbir dosya stage edilmedi veya commit edilmedi. `git diff --check` exit 0 verdi; ayrıca bu çalışma ağacında untracked olan migration/rapor/kılavuz dosyaları için trailing-whitespace taraması temiz geçti.

### 29.11.2026 yeniden doğrulama

Bu oturumda çalışma ağacı ve mevcut A09 raporu/kılavuzu okundu. Önceki kapanışta yazılı sonuçlar geçmiş kanıt olarak korundu; yeni çalıştırma sonucu gibi sunulmadı.

| Kontrol | Sonuç | Güncel kanıt |
|---|---|---|
| Git başlangıç durumu | PASS | `git status --short` ile mevcut eklemeler/değişiklikler görüldü; bunlar korunmuştur, stage/commit/reset/clean yapılmadı. |
| Standart test keşfi | PASS/SKIP | `.venv\Scripts\python.exe -m unittest discover -s tests -v`: 68 test, 55 geçti, 13 opt-in canlı SQL testi atlandı, 0 başarısız. |
| A09/A08/A05–A06 API-birim regresyonları | PASS | `.venv\Scripts\python.exe -m unittest tests.test_corporate_memory tests.test_collaborations tests.test_participants tests.test_finance -v`: 47/47 geçti. |
| Docker Engine | BLOCKED | `docker version` istemci 29.9.2 gösterdi; sunucuya `npipe:////./pipe/dockerDesktopLinuxEngine` bağlantısı dosya bulunamadı hatasıyla başarısız oldu. |
| LocalDB | BLOCKED | `sqllocaldb info MSSQLLocalDB` instance registry erişim hatası verdi; `sqlcmd -S '(localdb)\MSSQLLocalDB' -E -Q "SET NOCOUNT ON; SELECT DB_NAME()" -b` bağlantı zaman aşımı ve sunucu erişilemiyor hatası verdi. |
| Flask HTTP | BLOCKED | `Invoke-WebRequest -Uri 'http://127.0.0.1:5057/club-memory' -TimeoutSec 5 -UseBasicParsing`: hedef makine bağlantıyı reddetti. |
| Canlı A09 HTTP/SQL/devir/indirme | BLOCKED | Test için çalışan Flask servisi, SQL Server ve iki ayrı test kullanıcısı bağlantısı mevcut değil. Test çalıştırılmadı; PASS sayılmadı. |
| A05/A06/A07 canlı SQL regresyonları | BLOCKED | Erişilebilir SQL Server yok. Standart keşifte görülen opt-in SKIP'ler canlı başarı değildir. |
| A08/A09 canlı erişim güvenliği ve runtime SQL izinleri | BLOCKED | Web/DB servislerine erişilemedi; bu oturumda izin sorgusu veya yetkisiz canlı API isteği yürütülmedi. |
| Tarayıcı GUI E2E | BLOCKED | Uygulama HTTP endpoint'i dinlemiyor; gerçek tarayıcı akışı yürütülemedi. |

Güncel karar **KISMEN TAMAMLANDI**. Canlı kabul maddelerini yeniden kapatmak için Docker Desktop/SQL Server ve Flask web servisi başlatılmalı; ardından A09 iki temsilcili devir, kulüpler arası yetkilendirme ve private-volume indirme testi ile A05–A07 canlı regresyonları opt-in koşullarıyla çalıştırılmalı, A09 fixture temizliği ve veri sayımları doğrulanmalıdır. Bu oturumda uygulama veritabanına hiçbir yazma yapılmadı ve fixture oluşturulmadı.


