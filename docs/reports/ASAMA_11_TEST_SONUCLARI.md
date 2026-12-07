# Aşama 11 test planı ve sonuçları

Tarih: 2026-12-06. Test veritabanı: `(localdb)\MSSQLLocalDB` üzerindeki `Societas_A11_Test`. Bu turda SQL yazmaları yalnızca hedef DB guard'lı A11 canlı harness transaction'ında yapıldı ve geri alındı. Ana `Societas` üzerinde migration veya fixture DML çalıştırılmadı.

## Sonuç özeti

| Kontrol | Kapsam | Sonuç |
|---|---|---|
| A11-STATIC-01..08 | Dört view/procedure, bütçe kuralı, katılımcı sayımı, iptal semantiği, izin kaynağı, setup sırası, metadata/live DB guards | PASS — Python structural suite |
| A11-SQL2016-STATIC | A11 syntax/API yüzeyi Microsoft Learn ve proje hedefiyle karşılaştırıldı | PASS — statik uyumluluk incelemesi; gerçek runtime BLOCKED |
| A11-META-01 | Dört view, beş procedure, dört EXECUTE grant, view TOP(0) binding | PASS — SQL Server 2025 LocalDB, `11_verify_reporting_metadata.sql` |
| A11-MIG-01 | A11 schema ve permissions migration rerun | PASS — geçici, test hedefi guard'lı kopyalar; ikisi de exit 0 |
| A11-HALL-LIVE | Salon kaydı, scheduled minute, tarih başlangıç sınırı, boş sonuç | PASS — beklenen 60 dakika; bitişe eşit başlangıç filtresi dışlandı |
| A11-CLUB-LIVE | Event, distinct participant ve attendance aggregate; etkinliksiz kulüp | PASS — kayıt 2, katılım 1; boş kulüp NULL event satırı döndürdü |
| A11-BUDGET-LIVE | Approved gider, iki ödeme, budget function, bütçesiz yıl/club | PASS — bütçe 1000, gider 100, ödeme 50, kalan 50, kullanılabilir bütçe 900 |
| A11-EQUIP-LIVE | Active/cancelled allocation aggregate | PASS — aktif 2, iptal 1, geçmiş toplam 3, allocation satırı 2 |
| A11-AUTH-LIVE | Geçerli/eksik/uyuşmayan/inaktif aktör, bozuk HMAC, club scope, bütçe yetkisi | PASS — eksik/yanlış aktör, inaktif kullanıcı, imza ve bütçe erişimi reddedildi; yabancı kulüp satırı gizlendi |
| A11-PERM-LIVE | Rapor procedure EXECUTE ve doğrudan view SELECT | PASS — geçici `SocietasAppRole` üyesiyle prosedür çağrısı çalıştı, view SELECT 229 ile reddedildi |
| A11-ROLLBACK-LIVE | Fixture, audit trigger kayıtları ve geçici rol üyesi temizliği | PASS — transaction rollback sonrası tag/correlation/principal sayısı 0 |
| A11-APP-MAPPING | Kalıcı uygulama principal/rol üyeliği ve report grants | PASS — read-only query `SocietasAppLogin` → `SocietasAppRole` ve dört procedure EXECUTE doğruladı; report view direct SELECT grant yok |
| A11-SQL2016-01 | SQL Server 2016 SP1 syntax/runtime | BLOCKED — test edilen runtime 2025 LocalDB |
| A11-FINANCE-IDENTITY | Onaylı Windows servis kimliğiyle finans izin entegrasyonu | BLOCKED — DBA tarafından onaylanmış servis login'i mevcut değil |
| A11-FLASK-APP-LIVE | Flask connect() ile A11 test DB'ye bağlanıp procedure çağırma ve yetkisiz aktör testi | BLOCKED — role mapping var, fakat app connection config ve DPAPI credential bulunmuyor; `app.repositories` altında A11 report çağrı katmanı da yok |
| A05-SQL-LIVE | Katılımcı FK/unique/check/default/status testleri | NOT TESTED this turn — previous guarded run PASS; no event fixture available for rerun |
| A09-META-LIVE | A09 tabloları, prosedürleri ve least-privilege metadata | PASS — read-only guarded temp copy |
| A10-META-LIVE | A10 key/triggers/permissions metadata | PASS — read-only guarded temp copy |
| A06-A07-A08-A09-A10-APP-LIVE | Önceki aşama gerçek app/API testleri | BLOCKED/SKIP — test app connection/credential tanımlı değil; A08 scripti mevcut DB user'ı impersonate ediyor ve SQL write hedefi güvenli biçimde retarget edilmedi |

### Test sayıları

- Tam Python suite: **85 toplam / 71 PASS / 14 SKIP / 0 FAIL** (`unittest discover -s tests -v`).
- 14 SKIP: 13 opt-in A00–A10 live SQL/API testleri + A11 opt-in live testin normal suite skip'i. A11 live testi aşağıda ayrıca çalıştırıldı.
- SQL-artifact suite: **8 PASS / 0 FAIL**. Opt-in A11 live acceptance: **1 PASS / 0 FAIL**. A11 metadata, A09 metadata ve A10 metadata SQL kontrolleri bu turda ayrıca PASS verdi.
- A05 SQL regression önceki turda PASS'ti; bu turdaki read-only prerequisite sorgusunda 1 user ve 0 event bulunduğu için yeniden çalıştırılmadı. Bu tur için A05 sonucu **NOT TESTED** (geçmiş PASS kanıtı korunuyor).
- Live metadata check reported SQL Server **17.0.4025.3 RTM Express**. The session performing verification connected as the local Windows principal with database user `dbo` and `sysadmin=1`; it was not an app-identity test. This is not SQL Server 2016 SP1.
- İlk iki A11 harness denemesi test kodundaki `EXECUTE AS` sözdizimi ve internal prosedür çağrısı beklentisinden dolayı başarısız oldu; her iki transaction rollback edildi ve fixture kalıntısı 0 doğrulandı. Harness düzeltildikten sonraki final canlı koşu PASS'tir.

## Bağlantı ve test ortamı

- `127.0.0.1:14335`, `compose.yaml` içindeki `DB_HOST_PORT` host eşlemesidir (`127.0.0.1:${DB_HOST_PORT:-14335}:1433`). Bu Docker SQL Server örneği SQL Server 2025'tir; test sorgusunda yalnızca `Societas` vardı, `Societas_A11_Test` yoktu.
- Önceki `08001`, kısıtlı sandbox'ın host loopback/Docker API erişiminin engellenmesinden kaynaklandı. Yetkili host salt-okunur kontrolünde Docker SQL servisi healthy ve port eşlemesi aktifti. `Societas_A11_Test` için doğru bağlantı `(localdb)\MSSQLLocalDB` + Windows Integrated Authentication oldu.
- `MSSQLSERVER` varsayılan servisi SQL Server 2022'dir; bu örnekte iki Societas veritabanı da yoktur. LocalDB SQL Server 2025 (17.0.4025.3) üzerinde hem `Societas` hem `Societas_A11_Test` ONLINE idi. Farklı database ID ve farklı MDF/LDF yolları ile ayrılık doğrulandı. Test DB create date: 2026-12-06.
- `pyodbc 5.5.0`; ODBC Driver 18 ve 17 kurulu.
- Flask SQL bağlantı factory'si `app/repositories/participants.py:12` üzerinde `SOCIETAS_DB_CONNECTION` okur ve A10 signed session context'ini bağlantıya yazar. Ortamda bu değişken yoktu; `scripts/run_app.ps1` credential yoksa durur ve uygulama DB'si olarak `Societas` belirtir. A11 için ayrı bir report repository/route bulunmuyor. Bu sebeple uygulamanın gerçek login'ini A11 test kataloğuna yönlendirip rapor çağrısı yapmak mümkün olmadı.
- `.env` içindeki gizli değerler rapora/terminal çıktısına yazılmadı. Ana DB adı ve port gibi gizli olmayan ayarlar bellek içinde kontrol edildi. Audit signing key eşleşmesi de anahtar değerleri yazdırılmadan karşılaştırıldı.
- Test DB ilk durumda iş fixture'ları açısından boştu: bir user, üç role, sıfır club/event/hall allocation/equipment/budget/expense/payment. Dört report view ve beş procedure zaten bulunuyordu.
- Read-only sorguda `Societas_A11_Test` içinde `SocietasAppLogin` database user'ı ve kalıcı `SocietasAppRole` üyeliği bulundu. Dört rapor procedure EXECUTE grant'ı mevcut ve direct report view SELECT grant'ı yok. Bağlanan doğrulama oturumu `YUSUF\yusuf` / `dbo` / sysadmin idi; bu uygulama login testi değildir. DPAPI credential dosyası ile `SOCIETAS_DB_CONNECTION` ve `SOCIETAS_A11_TEST_CONNECTION` değişkenleri mevcut değildi; gerçek app bağlantısı bu nedenle denenemedi.
- `06_finance_app_permissions.sql` içindeki `DOMAIN\SocietasFinanceApp` bir placeholder. LocalDB'de karşılık gelen finance server login bulunmadı; DBA onayı/gerçek hesap yok.

## Çalıştırılan komutlar

Read-only LocalDB hedef doğrulaması, `master` kataloğunda:

```powershell
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d master -b -Q "SELECT @@SERVERNAME, DB_NAME(); SELECT name,state_desc FROM sys.databases WHERE name IN (N'Societas',N'Societas_A11_Test');"
```

Test DB'ye bağlandıktan sonraki ilk sorgu `SELECT DB_NAME()` idi ve `Societas_A11_Test` döndürdü. Metadata acceptance:

```powershell
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A11_Test -b -i database/tests/11_verify_reporting_metadata.sql
```

Canlı rapor testi:

```powershell
$env:SOCIETAS_RUN_A11_SQLSERVER_TESTS='1'
$env:SOCIETAS_A11_TEST_CONNECTION='DRIVER={ODBC Driver 18 for SQL Server};SERVER=(localdb)\MSSQLLocalDB;DATABASE=Societas_A11_Test;Trusted_Connection=yes;Encrypt=no;Connection Timeout=10;'
try { .\.venv\Scripts\python.exe -m unittest tests.test_reporting_live_sqlserver -v }
finally { Remove-Item Env:SOCIETAS_RUN_A11_SQLSERVER_TESTS,Env:SOCIETAS_A11_TEST_CONNECTION -ErrorAction SilentlyContinue }
```

Tam suite:

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests
```

A05 rollback testinin önceki çıktısında altı PASS assertion vardı; tag fixture sayısı 0 ve audit satır sayısı 4'ten 4'e değişmedi. Bu turdaki DB'de 0 event bulunduğundan A05 tekrarlanmadı. A09/A10 metadata SQL kontrolleri bu turda yalnızca okuma yapan, test DB'ye retarget edilmiş geçici kopyalarla exit code 0 verdi; orijinaller değiştirilmedi.

A11 migration source files `USE Societas` içerdiğinden orijinalleri çalıştırılmadı. Geçici kopyalarda hedef `Societas_A11_Test` için `DB_NAME()` guard eklendi ve script başına ayrı `SELECT DB_NAME()` preflight yapıldı. Her iki migration exit code 0 ile tamamlandı. Geçici kopyalar işlem bitince silindi; kaynak dosyalar değişmedi.

## Güvenlik ve rollback

- Raporlama testindeki her DML/DDL öncesi harness `SELECT DB_NAME()` çalıştırıp tam eşleşme aradı. Yanlış DB olsaydı test hemen başarısız olacaktı.
- Fixture verileri yalnızca `Societas_A11_Test` transaction'ında oluşturuldu. Event `Approved` olmadan önce etkin hall ve aktif hall allocation eklendi. Identity değerleri `SCOPE_IDENTITY()` ile alındı; `OUTPUT INSERTED` kullanılmadı.
- Audit trigger'ları mevcut imzalama anahtarıyla geçerli SYSTEM/USER bağlamlarında çalıştı. İmza secret'ı ve SQL key hiçbir çıktıya yazılmadı.
- `SocietasAppRole` geçici `WITHOUT LOGIN` DB kullanıcısına transaction içinde üye yapıldı; dört rapor prosedürü çalıştırıldı ve view'a doğrudan SELECT reddedildi. Test sonunda kullanıcı/rol üyeliği rollback edildi.
- Rollback sonrası fixture tag'iyle user, club, event, equipment, event type, audit correlation ve geçici principal sayıları toplamı 0 doğrulandı.
- `Societas` MDF/LDF ve içeriğine yazma yapılmadı; Docker SQL üzerinde de write yapılmadı.

## A11 kararı

Rapor nesneleri, report grants metadata'sı ve dört rapor davranışı SQL Server 2025 LocalDB'de PASS. `SocietasAppLogin` rol üyeliği doğrulandı, ancak gerçek Flask bağlantısından procedure call yapılmadı. Tam A11 kabulü **BLOCKED**: gerçek app bağlantı/actor testi, DBA onaylı finans servis principal'ı ve SQL Server 2016 SP1 runtime doğrulaması eksik. Bunlar kapanmadan A12'ye geçilmemelidir.

## SQL Server 2016 SP1 statik notu

README hedefi SQL Server 2016 SP1+. A11 kendi içinde `DATEDIFF_BIG` (SQL Server 2016+), A10 signed context bağımlılığı `SESSION_CONTEXT`/`sp_set_session_context` (SQL Server 2016+), A10 migration'ı `CREATE OR ALTER` (SQL Server 2016 SP1+) kullanır. A11'de daha yeni sürüme özel syntax görülmedi. Kaynaklar: Microsoft Learn [`DATEDIFF_BIG`](https://learn.microsoft.com/en-us/sql/t-sql/functions/datediff-big-transact-sql), [`SESSION_CONTEXT`](https://learn.microsoft.com/en-us/sql/t-sql/functions/session-context-transact-sql), [`CREATE PROCEDURE ... OR ALTER`](https://learn.microsoft.com/en-us/sql/t-sql/statements/create-procedure-transact-sql), [SQL Server 2016 SP1 release notes](https://learn.microsoft.com/en-us/sql/sql-server/sql-server-2016-release-notes). Bu statik inceleme gerçek 2016 SP1 migration/runtime denemesinin yerine geçmez; o doğrulama BLOCKED.

## Kabul ölçütlerinin güncel durumu

| Ölçüt | Durum | Kanıt / eksik |
|---|---|---|
| Dört reporting view ve beş procedure | PASS | SQL Server 2025 LocalDB metadata kontrolü ve binding smoke test |
| Uygulama rolünün gerekli prosedür izinleri ve doğrudan view SELECT yokluğu | PASS | `SocietasAppLogin` → `SocietasAppRole`; dört report EXECUTE ve sıfır direct view SELECT |
| Dört raporun gerçek test verisi sonuçları, auth ve rollback | PASS | A11 live harness 1/1; bütün DML test DB hedef guard'ından geçti |
| Gerçek Flask app connection ile procedure call ve unauthorized actor | BLOCKED | App DB credential/config yok; A11 app report repository/route yok |
| Test verisi yalnız `Societas_A11_Test` üzerinde | PASS | A11 harness `SELECT DB_NAME()` guard'ı ve transaction rollback; ana DB'ye write yok |
| Finansal servis kimliği/izinleri | BLOCKED | DBA onaylı servis login'i ve finans test ortamı yok |
| SQL Server 2016 SP1 runtime | BLOCKED | Doğrulanmış runtime SQL Server 2025 LocalDB 17.0.4025.3 |
| A05/A09/A10 regression | PASS / NOT TESTED | A09/A10 metadata bu turda PASS; A05 önceki PASS, bu turda fixture yok diye tekrarlanmadı |
| Tam Python test paketi | PASS | 85 test, 71 PASS, 14 SKIP, 0 FAIL |
| A11 rapor dosyaları ve `git diff --check` | PASS | Bu turda güncellendi; diff check hatasız |
| Aşama 11 genel kabul | BLOCKED | App, finance ve SQL 2016 runtime engelleri açık |
