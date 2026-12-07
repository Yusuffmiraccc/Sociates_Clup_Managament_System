# Aşama 11 — Raporlama Modülü Uygulama Raporu

Tarih: 2026-12-06
Genel sonuç: **PARTIAL / kabul BLOCKED**. A11 migration'ları ve dört rapor SQL Server 2025 LocalDB üzerindeki ayrı `Societas_A11_Test` veritabanında çalıştırıldı ve test fixture'ları transaction sonunda geri alındı. SQL Server 2016 SP1 ve gerçek uygulama login/DBA finans kimliği doğrulanmadığı için tam kabul verilmedi. A12 Flask Backend'e başlanmadı.

## İncelenen uygulama/veritabanı yapısı

Mevcut Python/Flask/pyodbc yapısı ve migration dosyaları incelendi. Gizli değerler hiçbir çıktıya veya rapora yazılmadı; bağlantı yapılandırması gereken canlı bağlantılar için bellekte kullanıldı. Test DB nesne ve metadata durumu doğrudan SQL Server'dan sorgulandı. Mevcut veri kaynakları: `Clubs`, `Events`, `EventTypes`, `Halls`, `HallAllocations`, `Equipment`, `EquipmentAllocations`, `EventParticipants`, `ClubBudgets`, `ExpenseRequests`, `Payments`, `fn_ClubAvailableBudget`.

## Oluşturulan/güncellenen dosyalar

- `database/schema/11_reporting.sql`
- `database/security/11_reporting_app_permissions.sql`
- `database/tests/11_verify_reporting_metadata.sql`
- `tests/test_reporting_sql_artifacts.py`
- `tests/test_reporting_live_sqlserver.py` (A11 opt-in, hedef DB guard'lı live test harness)
- `docs/asama11-raporlama.md`
- `docs/reports/ASAMA_11_TEST_SONUCLARI.md`
- `docs/reports/ASAMA_11_TAMAMLAMA_RAPORU.md`
- Fresh DB sırasına A11 schema/security eklemek için `scripts/setup_database.ps1`; README aşama tablosu ve migration listesi güncellendi.

## Uygulanan raporlar ve kurallar

| Rapor | View | Parametreli SQL procedure | Durum |
|---|---|---|---|
| Salon kullanımı | `vw_ReportHallUsage` | `usp_Report_HallUsage` | SQL Server 2025 LocalDB canlı fixture testi PASS; SQL 2016 SP1 BLOCKED |
| Kulüp ve etkinlik | `vw_ReportClubEvents` | `usp_Report_ClubEvents` | SQL Server 2025 LocalDB canlı fixture testi PASS; SQL 2016 SP1 BLOCKED |
| Bütçe ve gider | `vw_ReportBudgetExpenses` | `usp_Report_BudgetExpenses` | SQL Server 2025 LocalDB canlı fixture testi PASS; SQL 2016 SP1 BLOCKED |
| Ekipman kullanım/tahsis | `vw_ReportEquipmentUsage` | `usp_Report_EquipmentUsage` | SQL Server 2025 LocalDB canlı fixture testi PASS; SQL 2016 SP1 BLOCKED |

Salon süresi scheduled minutes; kullanım oranı üretilmedi. Katılımcılar event başına distinct user olarak toplandı; `Registered/Attended` kayıt sayımı ve gerçekleşmiş `Attended` ayrıldı. Bütçede Stage 06 function aynen kullanıldı; Approved gider tam tutarı ödenmemiş olsa da bütçeden düşer; ödeme ayrı gösterilir. Ekipman için ayrı demand tablosu olmadığı açıklandı; yalnızca allocation kaydı raporlanır. Tarih aralıkları yarı açık (`end > from`, `start < to`) ve eşit başlangıç-bitiş reddedilir.

Yetki prosedür seviyesinde uygulanır: coordinator kapsamı; kulüp kullanıcılarında aktif üyelik izolasyonu; bütçede ayrıca Financial Officer veya Club Representative kapsamı. Dört rapor prosedürü A10 signed session context'i `usp_Report_AssertActor` üzerinden parametre Actor ID ile karşılaştırır. `SocietasAppRole` yalnızca dört report procedure için EXECUTE alır, view SELECT almaz. Gelecek A12 backend actor ID'yi yalnızca doğrulanmış oturumdan türetmeli ve mevcut signed context bağlantı biçimini kullanmalıdır.

## Test sonucu

Yeni SQL-artifact structural suite 8 test içerir. 2026-12-06 son tekrar: tam Python suite 85 toplam, 71 PASS, 14 SKIP, 0 FAIL. Bu turda SQL-artifact suite 8/8 PASS, opt-in A11 canlı SQL testi 1/1 PASS, A11 metadata SQL PASS; A09 ve A10 metadata SQL kontrolleri PASS oldu. A05 SQL regression daha önce aynı disposable DB'de PASS olmuştu; bu turda temel event fixture'ı bulunmadığından yeniden çalıştırılmadı. Canlı test; dört raporun beklenen değerlerini, tarih sınırını, boş durumları, ödeme JOIN fanout'unu, signed context'i, rol prosedür erişimini, doğrudan view SELECT reddini ve rollback'i doğruladı.

## Aşama 11.1 bağlantı teşhisi ve canlı SQL kabulü

- `14335` yanlış/uydurulmuş bir port değil: `compose.yaml` bunu `DB_HOST_PORT` üzerinden loopback'e yayımlar; `.env` içindeki değer bellekte doğrulandı, gizli değerler raporlanmadı. Docker Compose SQL servisi SQL Server 2025 ve `127.0.0.1:14335 -> 1433` eşlemesiyle sağlıklıydı. Bu Docker örneğinde ana `Societas` var; `Societas_A11_Test` yok.
- Önceki `08001`, kısıtlı Codex/sandbox bağlamından host loopback ve Docker named pipe'a erişilememesinden kaynaklandı. Yönetici onaylı salt-okunur host probe'unda Docker servisi sağlıklı göründü ve bağlantı kuruldu. Bu test veritabanı için doğru bağlantı yolu TCP `14335` değil, Windows Integrated Authentication ile `(localdb)\MSSQLLocalDB` oldu.
- Makinede `MSSQLSERVER` servisi de çalışıyor (SQL Server 2022), fakat bu örnekte `Societas` veya `Societas_A11_Test` yok. LocalDB örneği SQL Server 2025 (17.0.4025.3); `Societas` ve `Societas_A11_Test` ONLINE ve farklı database ID/MDF/LDF dosyalarına sahip. Test DB `create_date`: 2026-12-06. Hiçbir işlem `Societas` hedefinde yapılmadı.
- Python `pyodbc 5.5.0`, ODBC Driver 18 ve 17 mevcut. Compose app bağlantısı `SOCIETAS_DB_CONNECTION` ile `db,1433`/`DB_NAME=Societas` içindir; host process'te A11 fixture bağlantısı tanımlı değildi. Son sorguda test DB'de kalıcı uygulama principal üyeliği doğrulandı. A11 canlı test Windows Integrated LocalDB bağlantısı kullandı.
- SQL Server 2016 SP1 kurulu değil. SQL Server 2025 LocalDB test sonucu 2016 uyumluluk kanıtı değildir.
- A11 migration kaynak dosyaları `USE Societas` içerdiğinden orijinalleri doğrudan çalıştırılmadı ve değiştirilmedi. Geçici dosya kopyalarında yalnızca hedef `Societas_A11_Test` olacak şekilde DB guard ve `USE Societas_A11_Test` eklendi. Her migration öncesi ayrı `SELECT DB_NAME()` preflight exact test DB adını doğruladı. Schema ve permissions migration'ları sıfır çıkış koduyla yeniden uygulandı.
- `database/tests/11_verify_reporting_metadata.sql` test DB guard'ı ve `:ON ERROR EXIT` ile `sqlcmd -d Societas_A11_Test` üzerinde PASS verdi. Dört view ve beş procedure bulundu, view `TOP(0)` bağlamaları derlendi; uygulama rolünde dört EXECUTE grant ve sıfır doğrudan view SELECT grant doğrulandı.
- İlk A11 canlı kabul testinin başlangıcında `Societas_A11_Test` iş fixture'ları açısından boştu: bir kullanıcı, üç rol ve event/club/finance/inventory satırı yoktu. İmzalama anahtarı eşleşmesi değerler çıktılanmadan doğrulandı. Son turdaki read-only sorgu `SocietasAppLogin` database user'ını ve kalıcı `SocietasAppRole` üyeliğini doğruladı.
- Yeni `tests/test_reporting_live_sqlserver.py` tek transaction içinde geçici kullanıcı/rol üyeliği ve sentetik iş kayıtları oluşturur; her DML/DDL öncesi `SELECT DB_NAME()` kontrolü yapar. Fixture, A07 etkinlik onayı öncesinde aktif salon tahsisi kurar ve kimlikleri `SCOPE_IDENTITY()` ile alır. Dört rapor beklenen sayısal sonuçlarla karşılaştırıldı; geçerli/uyuşmayan/imzası bozuk/inaktif aktör, kulüp kapsamı, bütçe yetkisi, doğrudan view SELECT reddi, boş kayıtlar, tarih sınırı ve çoklu ödeme fanout kontrolleri geçti. Test sonunda transaction rollback yapıldı; etiketli satır, audit satırı ve geçici DB kullanıcısı kalmadığı doğrulandı.
- İlk iki canlı denemede test harness'inin `EXECUTE AS` çağrısı ve doğrudan internal assertion prosedürüne yetki beklentisi hatalıydı. Her iki deneme rollback oldu ve kalıntı kontrolü sıfır döndü; harness düzeltildikten sonra son canlı test 1/1 PASS oldu.
- `06_finance_app_permissions.sql` gerçek DBA onaylı Windows servis login'i gerektirir. Böyle bir kimlik uydurulmadı veya izin genişletilmedi. A11 testinde procedure erişimi transaction içindeki `WITHOUT LOGIN` test kullanıcısıyla doğrulanıp geri alındı; kalıcı `SocietasAppLogin` mapping'i ayrı read-only metadata sorgusunda PASS, fakat gerçek uygulama login entegrasyonu BLOCKED.

### Son kabul turu: SQL 2016 incelemesi, principal ve regresyon

- Resmi proje hedefi README'de SQL Server 2016 SP1 veya üstü olarak tanımlı. A11 statik syntax denetiminde `DATEDIFF_BIG` ve A10'dan gelen `SESSION_CONTEXT`/`sp_set_session_context` SQL Server 2016 ve sonrasında; `CREATE OR ALTER` ise SQL Server 2016 SP1 ve sonrasında destekleniyor. A11'in geri kalan CTE, `THROW`, `TRY_CONVERT`, `ALTER VIEW/PROCEDURE`, `EXECUTE AS OWNER` ve `GRANT` kullanımlarında daha yeni sürüm gerektiren bir özellik bulunmadı. A11 için uyumsuzluk bulgusu ve kod düzeltmesi yok. Bu statik değerlendirmedir; SQL Server 2016 SP1 engine mevcut olmadığı için runtime uyumluluğu **BLOCKED**.
- Kaynak kanıtları: Microsoft Learn [`DATEDIFF_BIG`](https://learn.microsoft.com/en-us/sql/t-sql/functions/datediff-big-transact-sql), [`SESSION_CONTEXT`](https://learn.microsoft.com/en-us/sql/t-sql/functions/session-context-transact-sql), [`CREATE PROCEDURE ... OR ALTER`](https://learn.microsoft.com/en-us/sql/t-sql/statements/create-procedure-transact-sql) ve [SQL Server 2016 SP1 release notes](https://learn.microsoft.com/en-us/sql/sql-server/sql-server-2016-release-notes).
- Son turdaki read-only sorgu, `Societas_A11_Test` içinde `SocietasAppLogin` database user'ını ve kalıcı `SocietasAppRole` üyeliğini doğruladı. Dört rapor prosedürünün EXECUTE grant'ı mevcut, report view'larında doğrudan SELECT grant yok. Ancak Flask gerçek bağlantısı bu login ile denenmedi: app/A11 connection ayarları ortamda tanımlı değil ve DPAPI `app-login.credential.xml` dosyası mevcut değil. Gerçek app login ile uçtan uca doğrulama **BLOCKED**. A11 geçici `WITHOUT LOGIN` rol testi tek başına bunun yerine geçmez.
- `06_finance_app_permissions.sql` yalnızca DBA'nın oluşturup onayladığı, sysadmin olmayan Windows servis login'ini kabul eder. Dosyada `DOMAIN\SocietasFinanceApp` placeholder'ı bulunuyor; LocalDB'de `SocietasFinanceApp` login'i yok. Testte finans izinleri genişletilmedi; bu madde **BLOCKED**.
- A05 SQL regression, geçici hedef guard'lı kopyada çalıştırıldı: tüm A05 assertions PASS. İki kullanıcı, kulüp, EventType ve Draft event sadece A05 test transaction'ı içinde hazırlandı; script rollback'i bu ön-fixture satırlarını ve audit kayıtlarını da geri aldı. Etiketli satır 0 ve `AuditLogs` sayısı önce/sonra aynı (4) doğrulandı.
- A09 ve A10 metadata SQL kontrolleri, `USE Societas` satırları kaldırılıp test DB guard'ı eklenen geçici kopyalarla `Societas_A11_Test` üzerinde exit 0 verdi. Kaynak test SQL dosyaları değiştirilmedi.
- A06/A07/A08/A09/A10 Python canlı regression seti çalıştırılmadı. A06/A07/A09/A10 testleri uygulama bağlantısı/fixture akışını `SOCIETAS_DB_CONNECTION` üzerinden kullanıyor; test için app connection/credential yok. A08 SQL kontrolü `EXECUTE AS USER='SocietasAppLogin'` kullanır; principal mapping artık doğrulanmış olsa da script `USE Societas`, DML ve etiketli cleanup içerir ve güvenli test-DB kopyası/fixtures hazırlanmadığı için çalıştırılmadı. A06 SQL fixtures sabit etiketlerle kalıcı/audit yazımı yapabilir; test DB'de gerekli EventType/Hall fixture'ları da yoktu. Bunlar güvenli least-privilege regression testine hazır değildi.
- Final kontrolü: tam Python suite **85 / 71 PASS / 14 SKIP / 0 FAIL**; SQL-artifact **8/8 PASS**; A11 canlı test **1/1 PASS**; A11/A09/A10 metadata SQL PASS. A05 SQL önceki turda PASS; bu turda 0 event fixture olduğundan **NOT TESTED**. `git diff --check` hata vermedi (yalnızca CRLF uyarıları).

**Önceki A00–A10 live testleri:** 13 opt-in SQL/API testi tam suite içinde SKIP; A11 opt-in test de normal suite içinde SKIP (toplam 14). A09/A10 metadata kontrolleri bu turda PASS oldu. A05 SQL regression önceki turda PASS olmuştu; bu turda fixturesiz hedefte yeniden çalıştırılmadı. A06/A07/A08/A09/A10 tam uygulama regression'ı BLOCKED/NOT TESTED.

## Kabul kontrolü

- [x] Dört rapor için SQL view/procedure taslağı ve filtre parametreleri hazır.
- [x] Bütçe, distinct katılımcı, iptal ve boş envanter semantiği belgeli.
- [x] Report app role'a doğrudan view SELECT verilmemiş; procedure EXECUTE migration'ı hazır.
- [x] SQL script test DB'de uygulanıp view binding doğrulandı — SQL Server 2025 LocalDB PASS.
- [x] Test hedefi `Societas`'tan ayrı database ID ve fiziksel dosyalarla doğrulandı; fixture temizliği transaction rollback ile PASS.
- [x] Meta veri kabul betiği yanlışlıkla ana DB'ye geçişe karşı korundu — statik test ve SQL Server 2025 LocalDB çalıştırması PASS.
- [x] A11 syntax statik uyumluluk incelemesi — daha yeni sürüme özel özellik bulunmadı; runtime doğrulaması ayrı olarak BLOCKED.
- [ ] SQL Server 2016 SP1 runtime uyumluluğu — BLOCKED; 2016 runtime mevcut değil.
- [x] Dört rapor sonucu seeded test kayıtlarıyla karşılaştırıldı — PASS (SQL Server 2025 LocalDB).
- [x] Boş, ödeme fanout, date boundary, iptal tahsisi, NULL/boş kapsam ve cross-club senaryoları — kapsanan canlı senaryolar PASS; tüm olası kombinasyonlar kapsam dışı.
- [x] `SocietasAppLogin` kalıcı database user ve `SocietasAppRole` üyeliği ile dört rapor EXECUTE grant'ı — read-only metadata sorgusunda PASS; report view direct SELECT yok.
- [ ] Gerçek Flask bağlantısından test DB'ye bağlanıp rapor procedure çağırma ve unauthorized actor testi — BLOCKED; app credential/config bulunmuyor ve A11 report repository/route yok.
- [ ] DBA onaylı finans Windows service identity — BLOCKED; dış DBA önkoşulu eksik.
- [ ] A09/A10 metadata SQL regression — PASS; A05 SQL regression previous PASS / this turn NOT TESTED; A06/A07/A08/A09/A10 full live app regression — BLOCKED/SKIP, test app credential and safe fixture target are missing.
- [ ] A11 UI/API entegrasyonu — sonraki A12 Flask Backend kapsamıdır ve bu aşamada başlatılmadı.

## Ek özellikler ve sonraki adım

A08 collaboration, A09 memory/handover ve A10 audit tabloları mevcut olsa da zorunlu dört rapora gereksizce eklenmedi. Akıllı bütçe mevcut Stage 06 function'ı ile; kaynak uygunluğu event allocation verileriyle; etkinlik performansı yalnızca expected/registered/attended verileriyle sınırlı. Memnuniyet/sonuç metriği ve ekipman talep kaydı yoktur.

Gerekli dış işlem: uygulama sahibi/DBA, `Societas_A11_Test` için onaylı app bağlantı credential'ını güvenli kanaldan sağlamalı ve gerçek Flask connection factory üzerinden procedure call testine izin vermeli; DBA ayrıca finans servis kimliğini ve minimum izinleri onaylamalı. SQL Server 2016 SP1 runtime testi de yapılmalı. Bu engeller kapanmadan A11 tam kabul edilmez ve A12'ye geçilmez.
