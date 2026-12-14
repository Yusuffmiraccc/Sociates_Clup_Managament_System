# Societas — Tam Denetim ve Kabul Raporu

**Tarih:** 13.12.2026 (Europe/Istanbul)  
**Genel durum:** **PARTIAL** — yerel test altyapısı düzeltildi ve birim/API suite'i geçti. Kanonik DB kararı, yapılandırılmış veritabanındaki yetkiler, SQL canlı paritesi ve tarayıcı/SQL kabul akışları açık kaldı.

## Özet

- `.env` içindeki `DB_NAME=Societas_Import`; Compose çalışma DSN'si bu değeri kullanıyor. `.env.example`, README temiz kurulum adımları ve SQL kurulum/migration kaynakları `Societas` hedefliyor. Önceki [Aşama 2.1 kararı](ASAMA_02_1_KANONIK_DB_KARARI.md) kanonik veri kaynağını kanıtla seçememiştir. Bu denetim de seçim yapmaz.
- `Societas_A11_Test`, SSMS'de `127.0.0.1,14335` sunucusunda **ONLINE**, `is_read_only=0` olarak görüldü. Katalog incelemesi salt okunurdu; test DB'ye yazı, schema değişikliği veya migration yapılmadı.
- Başlangıçtaki pytest çalıştırması 104 geçti, 17 atlandı ve 21 subtest geçti. Bu devam turunda SQL hedef güvenlik regresyonları eklendi; güncel final sonuçları aşağıdaki 13.12.2026 ekindedir. `test-results-review.txt` değiştirilmedi.
- Canlı testlerin güvenli hedef/bağlantı önkoşulları mevcut değil. Özellikle bazı opt-in testler fixture'ları commit ediyor ve `.env` hedefi Import iken açılmaları güvenli değil.
- SQL Server uygulama login'inin `Societas_Import` içinde `db_owner` üyesi olduğu Aşama 2.1 kataloğunda kayıtlıdır. Yetki değişikliği yapılmadı; önce kanonik hedef ve gerekli izinler belirlenmelidir.

## DB hedefi ve güvenlik

| Kanıt | Gözlem | Durum |
|---|---|---|
| `.env` | `DB_NAME=Societas_Import` (sır değerleri okunup raporlanmadı) | Yapılandırılmış hedef: **Societas_Import** |
| `compose.yaml` | `DATABASE=${DB_NAME:-Societas}` ve ODBC 18 `Encrypt=yes;TrustServerCertificate=no` | Compose hedefi `.env` değerine bağlı |
| `.env.example`, README, `database/create_database.sql`, `scripts/setup_database.ps1`, migration guard'ları | Temiz kurulum/hedef `Societas` | Proje dokümanı hedefi: **Societas** |
| `Societas_A11_Test` metadata sorgusu | ONLINE, read-only değil; ayrı DB | Test DB adayı; test suite'in tam önkoşulları doğrulanmadı |
| Önceki Aşama 2.1 raporu | `Societas` ve `Societas_Import` şema/veri/SQL nesneleri ayrışıyor; Import login `SocietasAppRole` yanında `db_owner` üyesi | Kaynak kanıtı çatışıyor; geçiş kararı yok |
| A11-Test rol sorgusu | `SocietasAppLogin` → `SocietasAppRole`; `db_owner` üyesi `dbo` | Sadece bu test DB'sine ait gözlem |

**Kanonik DB sonucu:** **KARAR İÇİN EK KANIT GEREKLİ.** Uygulamanın yapılandırılmış hedefi Import'tır; bu, Import'ın iş verisinin kanonik sahibi olduğunu kanıtlamaz. Societas kurulum/README kanıtına sahip, Import ise etkin `.env` hedefidir ve farklı veriler/nesneler taşır. Güvenli sonraki adım, veri sahibi/DBA'nın kanonik kayıt kaynağını ve hedef geçiş tarihini onaylaması; sonra iki DB için yedekli, satır/kimlik/ilişki bazında mutabakat planı hazırlamasıdır.

## SQL ve A11-Test envanteri

A11-Test'te salt okunur katalog sorgusu; nesne türü, modül uzunluğu/parametre metadata'sı ve tablo sayımlarını döndürdü. Envanterde 67 stored procedure, 29 trigger, 4 view ve 2 scalar function görüldü. `EventTypes`, `usp_EventType_List/Save`, `usp_Equipment_List/Save`, `usp_EquipmentAllocation_Save`, `usp_Event_List`, `usp_Hall_List`, `usp_HallAllocation_List` ve A11 rapor procedure/view adları katalogda mevcuttu. Bu varlık kontrolü gövde doğruluğu, kolon/result-set uyumu veya kaynak paritesi anlamına gelmez.

A11-Test tablo satır sayıları (`sys.dm_db_partition_stats`, tablo başına toplam; iş verisi alanları okunmadı):

| Tablo | Satır | Tablo | Satır |
|---|---:|---|---:|
| AuditLogs | 1154 | AuditSigningKeys | 1 |
| ClubBudgets | 0 | ClubDecisions | 0 |
| ClubDocuments | 0 | ClubMemberships | 0 |
| Clubs | 0 | ClubTasks | 0 |
| CollaborationClubs | 0 | Collaborations | 0 |
| CollaborationTasks | 0 | Equipment | 0 |
| EquipmentAllocations | 0 | EventParticipants | 0 |
| Events | 0 | EventTypes | 1 |
| ExpenseRequests | 0 | HallAllocations | 0 |
| Halls | 1 | HandoverDecisions | 0 |
| HandoverDocuments | 0 | HandoverTasks | 0 |
| ManagementHandovers | 0 | Payments | 0 |
| Roles | 3 | UserRoles | 1 |
| Users | 3 | | |

Önemli sonuç: Test DB'de raporların beklediği birçok operasyon tablosu boş. Salt okunur inceleme nedeniyle raporların sonuç doğruluğu ve live CRUD/iş kuralı davranışı çalıştırılmadı. A11 katalog çıktısındaki kaynak modül metinleri ile birebir tam tanım diff'i tamamlanmadı. Önceki Aşama 2.1 raporunda Import için tespit edilen placeholder procedure/view'lar ayrı DB'ye aittir; A11-Test'e mal edilmemelidir.

## TLS / bağlantı yolu

- Compose'daki uygulama DSN'si ODBC Driver 18, `Encrypt=yes`, `TrustServerCertificate=no` kullanıyor; güvenlik düşürülmedi ve bu ayarlar değiştirilmedi.
- Host Python ODBC üzerinden SQL'e katı sertifika doğrulamalı erişim denemesi `SQLSTATE 08001` ile başarısız oldu. `.env` içindeki Compose servis adı `db` host dışından çözümlenmedi; loopback port denemesinde de TLS bağlantısı kurulamadı. Bu nedenle bu denemeden güncel uygulama oturumunun `encrypt_option` değeri çıkarılamaz.
- Önceki envanter raporu uygulama bağlantısında `SELECT 1` ve `TrustServerCertificate=no` kaydetmiş; DMV yetkisi ve sertifika SAN/issuer/thumbprint kanıtı eksikti. Bu rapor tarihsel kanıtı güncel TLS oturum ölçümü yerine kullanmıyor.
- **Kalan önkoşul:** Uygulamanın gerçek çalışma ağında, CA zinciri ve `db` sertifika adı doğrulanan bağlantı üzerinden uygulama oturum kimliğiyle `sys.dm_exec_connections.encrypt_option` ve `DB_NAME()` sorgusu. `TrustServerCertificate` değişmeden yapılmalı. Sertifika doğrulama hatasında test durmalı.

## Testler ve skip değerlendirmesi

Başlangıç ve final komutu: `\.venv\Scripts\python.exe -m pytest -p no:cacheprovider .\tests -q -rs` — **104 passed, 17 skipped, 21 subtests passed**. Kökten `\.venv\Scripts\python.exe -m pytest -q` de **104 passed, 17 skipped** verdi. Böylece root `a11_reporting_test.py` ve `test-results-review.txt` yanlış test modülü olarak toplanmıyor.

| Skip grubu | Sayı / neden | Güvenli disposition ve gereken işlem |
|---|---|---|
| A08 `tests/test_a08_live_sqlserver.py` | İlk ölçümde 3; fixture/app bağlantıları yok | **BLOCKED.** Devam turunda bağlantılar `Societas_A08_Test` ve strict TLS olarak zorunlu; `DB_NAME()` guard'ı yazımdan önce çalışır. DB henüz kurulup doğrulanmadı. |
| A07 `tests/test_asama07_live_sqlserver.py` | 9; `SOCIETAS_RUN_SQLSERVER_TESTS` kapalı | **BLOCKED.** Fixture'ları standart uygulama bağlantısıyla commit ediyor/temizliyor. Yalnız `a07-db` izole Compose örneği, CA doğrulaması ve test login'i hazırlandıktan sonra çalıştırılabilir. Mevcut Docker Engine erişimi kullanılamadı. |
| A10 `tests/test_audit_live_sqlserver.py` | 2; opt-in bayrağı ve fixture/app bağlantıları eksik | **BLOCKED.** Kalıcı test fixture yazımı ve cleanup yapar; Import'a bağlanmamalı. A10 işaretli izole DB/kimlikleri gerekli. |
| A09 `tests/test_corporate_memory_live_sqlserver.py` | 1; opt-in bayrağı ve fixture/app DB bağlantısı eksik | **BLOCKED.** SQL ve dosya fixture'ı/cleanup gerektiriyor; bu turda container ve belge storage doğrulanmadı. İzole fixture DB ve root sınırları doğrulanmalı. |
| A06 `tests/test_finance_live_sqlserver.py` | 1; fixture yok | **BLOCKED.** Önceden kurulu test fixture ve ayrı app identity gerekli; fixture DB hedefi doğrulanmadı. |
| A11 `tests/test_reporting_live_sqlserver.py` | 1; opt-in bayrağı ve `SOCIETAS_A11_TEST_CONNECTION` yok | **BLOCKED.** Kod `Societas_A11_Test` hedefini denetliyor ve tüm test DML'sini rollback ediyor; ancak host strict-TLS ODBC bağlantısı kurulamadı. Uygulama ağında sertifika doğrulamalı bağlantı sağlanınca bu test güvenle çalıştırılabilir. |

Skips PASS sayılmadı. Önceki Aşama 15 raporundaki A07/A11 canlı test sonuçları o tarihteki başka izole runner/bağlantı kanıtıdır; bu turda yeniden çalıştırıldığı iddia edilmemektedir.

## Kod, güvenlik ve UI kapsamı

| Alan | Durum | Kanıt / sınır |
|---|---|---|
| Test keşif/cache altyapısı | **PASS** | Yeni `pytest.ini`: `testpaths=tests`, `python_files=test_*.py`, cache provider kapalı. README canonical komutu güncellendi; eski rapor dosyası korundu. |
| Unit/API regression suite | **PASS** | İstenen pytest komutunun gerçek çıktısı yukarıda. |
| Python/JS syntax | **PASS** | Cache klasörleri hariç app/tests altındaki 39 Python kaynağı `compile()` ile ve JavaScript dosyaları `node --check` ile geçti. İlk `compileall` çağrısı `.pytest_cache` erişim uyarısı verdi; temiz doğrulama cache hariç yapıldı. |
| Auth/CSRF/audit unit testleri | **PASS** | Genel suite'te ilgili testler geçti; SQL signing/permission canlı testi A10 skip. |
| Import uygulama login yetkileri | **FAIL** | Önceki canlı katalog raporu `SocietasAppLogin` için `db_owner` üyeliğini kaydediyor. Etkin `.env` hedefi Import. Yetki gereksinimi, kanonik DB kararı ve kurtarma yolu belirlenmeden hiçbir izin değiştirilmedi. |
| SQL kaynak ↔ canlı modül paritesi | **BLOCKED** | A11-Test'te nesne/parametre envanteri alındı, tüm tanım/gövde/bağımlılık eşlemesi yapılamadı; Import/Societas parite bulguları önceki raporda yer alıyor. |
| CRUD ve modül iş kuralları | **PARTIAL** | Unit/API testleri geçti. Canlı A01–A11 SQL CRUD ve business-rule suite'leri bu turda çalıştırılmadı. |
| Dört raporun bağımsız sonuç doğrulaması | **NOT RUN** | Canlı A11 test ve rapor query sonuçları çalıştırılmadı. |
| Tarayıcı E2E | **PARTIAL** | Canlı `/club-memory` ve `/reports` sayfaları okundu; hafıza sayfası “İşlem için yetkiniz yok” gösterdi. Rapor sorgusu veya form gönderilmedi; rol bazlı E2E tamamlanmadı. |
| Migration/seed/veritabanı değişikliği | **PASS** | Yok. Yalnız SSMS SELECT/katalog sorguları çalıştırıldı; DB, Compose servisi ve volume değiştirilmedi. |

## İlk rapor güncellemesinde değiştirilen dosyalar

- `pytest.ini` — pytest'i `tests/` altıyla sınırlar ve `.pytest_cache` yazımını kapatır.
- `README.md` — doğrulanan pytest komutunu ekler; fixture yazan canlı SQL suite'lerini Societas_Import'a açma talimatını kaldırıp izole ortam dokümanına yönlendirir.
- `docs/FINAL_ACCEPTANCE_REPORT.md` — bu kabul raporu.

Bu ilk rapor güncellemesinde kod, migration, SQL nesnesi, app config, veritabanı veya fixture verisi değiştirilmemişti. 13.12.2026 devamındaki değişikliklerin tamamı aşağıdaki ekte listelenmiştir.

## Kalan işler ve kesin sonraki işlemler

1. DBA/veri sahibi, `Societas` ve `Societas_Import` arasında kanonik veri kaynağını yazılı olarak belirlemeli. O zamana dek hedef değiştirme, veri kopyalama/birleştirme ve migration yapılmamalı.
2. Doğrulanmış `Societas_Import` uygulama login'inin gereksinim duyduğu procedure/tablo izinleri çıkarılmalı; `db_owner` kaldırma planı ancak test DB'sinde izin matrisi, yedek ve admin recovery yolu ile doğrulandıktan sonra onaylanmalı.
3. A11 strict TLS ODBC erişimini uygulama network namespace'inde kur: CA zinciri yüklenmiş, `HostNameInCertificate=db`, `Encrypt=yes`, `TrustServerCertificate=no`. Host ODBC 08001 hatası çözülmeden bağlantı doğrulamasını tamamlandı sayma.
4. A11 canlı rollback testi ve dört rapor sonuç testini yalnız `Societas_A11_Test` üzerinde, test başında `DB_NAME()` kontrolüyle çalıştır. A06/A08/A09/A10/A07 için ayrı, açıkça disposable DB'ler ve test bağlantıları hazırla; hiçbir flag'i Import'a yönlendirerek açma.
5. Kaynak SQL ile seçilmiş kanonik DB arasında tüm kolon/constraint/index/module/permission tanımlarını karşılaştır; SQL gövdelerini parametre ve bağımlılık seviyesinde incele. Placeholder ve eksik nesneler için önce rapor, sonra kontrollü geçiş planı çıkar.
6. Eksik SQL canlı suite'lerini çalıştırdıktan sonra pytest tam suite'i tekrar çalıştır. Sonra rol bazlı tarayıcı E2E (dashboard, definitions, event, participant, allocations, reports) testlerini izole DB ile tamamla.
7. (Tamamlandı) Cache hariç Python syntax taraması ve `git diff --check` temiz geçti.

## Nihai durum matrisi

| Kabul ölçütü | Durum |
|---|---|
| Test toplama ve unit/API regresyonu | **PASS** |
| Kanonik veritabanı | **BLOCKED** — ek kanıt gerekli |
| İzole SQL test hedefleri | **PARTIAL** — A11_Test var; tüm suite hedefleri/bağlantıları hazır değil |
| SQL kaynak/live paritesi | **BLOCKED** |
| TLS oturum kanıtı | **PASS (12.12.2026 app oturumu)** / **BLOCKED (bu turda yenileme)** |
| Import app login least privilege | **FAIL** |
| Canlı CRUD/iş kuralı ve rollback | **BLOCKED / NOT RUN** |
| Dört rapor doğruluğu | **NOT RUN** |
| Tarayıcı E2E | **PARTIAL** — iki salt okunur ekran açıldı; rol/yazma akışları çalıştırılmadı |
| Genel kabul | **PARTIAL** |

## Devam ve son doğrulama eki — 13.12.2026

Bu ek, yukarıdaki ilk kabul raporundaki geçici sayımları ve test edilebilirlik ifadelerini günceller. Önceki raporlar ve `test-results-review.txt` korundu. Bu devamda hiçbir canlı SQL yazımı, migration, seed, fixture, DDL veya DML çalıştırılmadı; servis/volume yeniden oluşturulmadı.

### Test baz çizgisi ve final çalıştırması

Güncel komutlar:

- `\.venv\Scripts\python.exe -m pytest -p no:cacheprovider .\tests -q -rs` — **114 passed, 17 skipped, 40 subtests passed**.
- `\.venv\Scripts\python.exe -m pytest -q` — **114 passed, 17 skipped**.
- `\.venv\Scripts\python.exe -m pytest -p no:cacheprovider --collect-only .\tests -q` — **131 tests collected**.
- Python syntax taraması: `app`, `tests`, `scripts` ve parola betiği içindeki 45 Python dosyası, 0 hata. `app/static/js` altındaki JS dosyalarının tamamı `node --check` ile geçti.
- `git diff --check` geçti; yalnız Windows satır sonu dönüşümü uyarıları var.

17 skip'in tam dağılımı: A08 3 (fixture bağlantısı yok); A07 9 (`SOCIETAS_RUN_SQLSERVER_TESTS=1` kapalı); A10 2 (`SOCIETAS_RUN_A10_SQLSERVER_TESTS=1`, test anahtarı ve fixture/app bağlantıları yok); A09 1 (opt-in ve app/fixture bağlantıları yok); A06 1 (opt-in ve A06 fixture kurulumları yok); A11 1 (opt-in ve açık A11 test bağlantısı yok). Bunların hiçbiri PASS sayılmadı. `--collect-only` canlı testleri çalıştırmaz.

`105 passed / 16 skipped` ve `104 passed / 17 skipped` kayıtları aynı 121 testlik toplamı ifade eder; bir testin PASS/SKIP durumu değişmiş olabilir. Önceki 105/16 ham pytest çıktısı veya test-environment snapshot'ı depoda bulunamadı. `test-results-review.txt`, farklı `unittest discover` koşusunun `Ran 118 tests, skipped=15` çıktısıdır. Bu kanıtlarla hangi tek testin değiştiği belirlenemiyor. Sonraki iki devam düzeltmesiyle 10 SQL hedef güvenlik testi var; final collection 131 ve sonuç 114/17 oldu.

### Uygulanan güvenlik ve regresyon düzeltmeleri

- `tests/_sqlserver_safety.py` ve `tests/test_sqlserver_safety.py`: bağlantı dizesinde tam DB/server hedefi, `Encrypt=yes`, `TrustServerCertificate=no` ve bağlantı kurulduktan sonra gerçek `DB_NAME()` kontrolü için ortak guard'lar; testler yanlış DB'de rollback ederek durur. 10 test metodu ve 19 subtest geçti.
- A06 SQL fixture betiklerinin tamamı `Societas_A06_Test` guard'ına kilitlendi; `USE Societas` çıkarıldı. A06 Python suite'i de fixture ve app DSN'lerini bu DB'ye bağlar ve strict TLS ister.
- A07 testleri her app bağlantısını `a07-db,1433`, `DATABASE=Societas`, strict TLS ve gerçek `DB_NAME()` ile denetler. `Societas` burada yalnız A07'nin izole SQL Server örneğinde kullanılabilir.
- A08/A09/A10/A11 testleri sırasıyla `Societas_A08_Test`, `_A09_Test`, `_A10_Test`, `_A11_Test` hedeflerini hem fixture hem uygulama bağlantısında doğrular; strict TLS ve gerçek DB adı ilk yazımdan önce kontrol edilir.
- Yeni `scripts/verify_sql_tls.py` sırları yazdırmadan gerçek `SOCIETAS_DB_CONNECTION` üzerinden sunucu/DB adı ve DMV `encrypt_option` kontrolü yapar. Komut: `docker compose exec -T web python scripts/verify_sql_tls.py`. Bu turda çalıştırılmadı; imajda dosyanın bulunması için build gerekir, ancak Docker daemon erişimi yoktu ve servis yeniden kurulmadı.
- `scripts/provision_audit_signing_key.py` varsayılan DSN'sindeki `TrustServerCertificate=yes` kaldırıldı. Betik artık bağlantıdan önce `Encrypt=yes;TrustServerCertificate=no` şartını denetliyor; varsayılan yerel bağlantıya `HostNameInCertificate=db` ekliyor. Audit key provision betiği çalıştırılmadı. Regresyon testi eklendi.
- `reset_docker_user_password.py` strict TLS ve `HostNameInCertificate=db` kullanıyor; parola güncellemeden önce gerçek `DB_NAME()` değerinin `Societas` olduğunu doğruluyor. Betik çalıştırılmadı; regresyon testi eklendi.
- Finans test yönergeleri A06 disposable DB'ye yönlendirildi; eski gevşek TLS'li A07 canlı çalışma örneği kaldırıldı.

### Canlı DB, TLS ve çalışma zamanı kanıtı

- [Aşama 2 envanterinin 12.12.2026 eki](ASAMA_02_VERITABANI_ENVANTERI.md), o gün çalışan `web` konteynerindeki ODBC 18 bağlantısının `Societas_Import` hedefine gittiğini ve aynı uygulama SPID'inde DBA'nın salt okunur DMV sorgusuyla `encrypt_option=TRUE` ölçtüğünü kaydediyor. Aynı DSN'de `Encrypt=yes;TrustServerCertificate=no` ile `SELECT 1` başarılı kaydedilmiş. Bu, **12 Aralık'taki canlı TLS oturumu için PASS kanıtıdır**; bağlantı ayarı bu devam sırasında gevşetilmedi.
- Bu turun 13 Aralık güncel yenilemesinde `docker ps` şu hatayla başarısız oldu: `permission denied while trying to connect to the docker API at npipe:////./pipe/dockerDesktopLinuxEngine`. `GET http://127.0.0.1:8080/health/db` 8 saniyede timeout oldu. Bu nedenle güncel container içi DMV sorgusu ve güncel TLS handshake'i yenilenemedi; tarihsel PASS bugünkü oturum için yeniden kanıtlanmış sayılmaz.
- Daha önce yerel sertifika dosyalarının incelenmesi `server.crt` SAN `DNS:db` ve issuer `Societas Local Development CA` olduğunu gösterdi. Compose SQL Server servisine bu sertifikayı bağlayan/kurulumunu gösteren bir mount veya ayar yok; dosyanın çalışan SQL Server sertifikasıyla ilişkisi doğrulanamadı. Strict TLS doğrulama aracı bu bağımlılık sağlandığında çalıştırılmalı.
- [Aşama 2.1 DB kararı](ASAMA_02_1_KANONIK_DB_KARARI.md) ve [Aşama 2 envanteri](ASAMA_02_VERITABANI_ENVANTERI.md) farklı tarihli DB'lere özgü katalog karşılaştırmalarını içerir. Aktif deployment `Societas_Import`; repo setup/migration varsayılanı `Societas`; `Societas_A11_Test` ayrı test DB'sidir. Kanonik seçim hâlâ **KARAR İÇİN EK KANIT GEREKLİ**. A11_Test'in önceki envanterde ONLINE görülmesi, bu turun tüm live suite hedeflerinin/izinlerinin hazır olduğunu kanıtlamaz.
- Önceki A2.1 kaydında Import uygulama login'i `db_owner` üyesiydi. Gerçek SQL çağrıları ile izin matrisi bu turda tam çıkarılamadı; DB erişimi yok. `db_owner` üyeliği raporlanmış güvenlik bulgusudur (**FAIL**); yetkiler kanonik DB kararı, test DB'si ve kurtarma planı doğrulanmadan değiştirilmedi.
- Önceki A2.1 kaynak/live karşılaştırması `ResourceAllocationAudit` yalnız canlıda, 9 placeholder procedure, 3 placeholder view, live-only nesneler ve derin gövde/constraint parity boşlukları raporlamıştı. Bunlar `Societas_Import` bulgularıdır. Bu turda canlı kataloglara ulaşılamadığından yeni diff yapılmadı; A11_Test veya `Societas` için aynı sonuç varsayılmamalı.

### Tarayıcı ve kalan kapsam

Gerçek tarayıcı oturumunda `/club-memory` açıldı; kullanıcı `#136` için “İşlem için yetkiniz yok” gösterildi. `/reports` sayfası açıldı ve filtre/form kontrolleri görüldü; rapor talebi gönderilmedi. Bu, iki sayfanın yüklenebildiğini doğrular; API/SQL rapor sonucu, rol bazlı kapsam, CRUD veya kabul E2E'si değildir. Kalıcı işlem yapılmadı.

### Değişen dosyalar ve nihai kabul

Bu devam kapsamında: `Dockerfile`, `reset_docker_user_password.py`, `scripts/verify_sql_tls.py`, `scripts/provision_audit_signing_key.py`, `tests/_sqlserver_safety.py`, `tests/test_sqlserver_safety.py`, `tests/test_finance_live_sqlserver.py`, `tests/test_asama07_live_sqlserver.py`, `tests/test_a08_live_sqlserver.py`, `tests/test_corporate_memory_live_sqlserver.py`, `tests/test_audit_live_sqlserver.py`, `tests/test_reporting_live_sqlserver.py`, `tests/test_reporting_sql_artifacts.py`, `database/tests/06_*.sql` (12 dosya), `docs/asama06-butce-finans.md` ve bu rapor güncellendi. Önceden çalışma ağacında bulunan kullanıcı değişiklikleri korundu.

**Genel durum PARTIAL.** Unit/API suite ve statik güvenlik regresyonları PASS. Strict TLS'nin 12.12 tarihli canlı kanıtı PASS, bu turun güncel yenilemesi BLOCKED. Live SQL suite'leri, dört raporun gerçek sonuçları, tam kaynak/DB paritesi, DB izin matrisi ve rol tabanlı UI E2E'si BLOCKED veya NOT RUN. Kanonik DB kararı için DBA/veri sahibi onayı gerekiyor; bu belirsizlik çözülmeden DB hedefi, schema, veri ve izinler değiştirilmemeli.

## Gerçek tarayıcı rol kontrolü — 13.12.2026 devamı

### Kapsam ve veri güvenliği

Bu devamda uygulama `http://127.0.0.1:8080` adresinde gerçek Chrome tarayıcısında açıldı. `/health/db` `200` ve `{"database":"available","status":"ok"}` döndürdü. Uygulama bağlantısının hedefi `Societas_Import` olarak doğrulandı; strict TLS açıktı, ancak DMV `encrypt_option` okuması SQLSTATE 42000/izin kısıtıyla **BLOCKED** kaldı. Bu nedenle oturum açma/çıkışın denetim kaydı yazacağı ana DB'de yeni oturum ve iş akışı yazmaları yapılmadı. `Societas_Import` üzerinde fixture/sahte veri veya migration oluşturulmadı.

### Tarayıcıda yürütülen test kaydı

| URL / ekran | Rol | Denenen işlem | Beklenen | Gerçek sonuç | Durum |
|---|---|---|---|---|---|
| `/finance` Bütçe ve Giderler | Mevcut Financial Officer oturumu | Ekranı açma ve kayıtlar yüklenene dek bekleme | Ekran ve mevcut liste yüklenir | Sayfa render edildi; `/api/finance/budgets` mevcut satır döndürdü, expenses/payments boş diziler döndürdü | **PASS** (salt okunur yükleme) |
| `/finance` | Financial Officer | Zorunlu alanları boş bırakıp gider formunu gönderme | Tarayıcı doğrulaması gönderimi engeller | Yerel HTML doğrulaması “Lütfen bu alanı doldurun.” gösterdi; POST yapılmadı | **PASS** (negatif form kontrolü) |
| `/reports` Raporlar | Financial Officer | Menü bağlantısıyla açma, varsayılan sorgu ve bütçe/gider filtresini (clubId 1, 2026–2027) sorgulama | Yetkili rol ekranı açar; veri varsa sonuç, yoksa boş durum gösterilir | Sayfa açıldı; iki sorgu da “Bu ölçütler için rapor kaydı bulunamadı.” boş durumunu gösterdi | **PASS** (ekran/boş durum; rapor doğruluğu değil) |
| `/dashboard` | Financial Officer | Doğrudan açma | Yetkili açılış ekranına gider | `/finance` adresine yönlendi | **PASS** |
| `/definitions`, `/events`, `/allocations`, `/my-club`, `/participants`, `/collaborations`, `/club-memory` | Financial Officer | Yetkisiz sayfaları URL ile doğrudan açma | Sunucu rol izni vermemeli | Her birinde yetki reddi ekranı görüldü | **PASS** (bu rol için negatif sayfa erişimi) |
| `/api/clubs` | Financial Officer | API'yi doğrudan çağırma | Sunucu yetkisiz isteği reddeder | JSON rol/yetki hatası döndü | **PASS** (negatif API erişimi) |
| Tarayıcı konsolu | Financial Officer | Sayfa etkileşimlerinden sonra error/warn kayıtlarını okuma | İstemci hatası olmamalı | Konsolda error/warn kaydı yoktu | **PASS** |
| Oturum açma/çıkış ve diğer roller | Temsilci, Koordinatör, Finans | Her rol hesabıyla taze login/logout | Yetkili test hesaplarıyla oturum açma ve kapatma | Bu ortamda finans rolü zaten oturum açmıştı; yeni giriş/çıkış yapılmadı. Belgelenmiş tek rol hesabı koordinatör hesabı; temsilci/finans için güvenli test kimlik bilgisi bulunamadı. Ana DB denetim yazımı nedeniyle mevcut hesapla login/logout denenmedi. | **BLOCKED** |
| Etkinlik, katılımcı, tahsis, bütçe/gider yazma akışları | İlgili roller | Uçtan uca create/update/approve/release | İzole DB'de kaydet ve yeniden oku | İzole tarayıcı test veritabanı doğrulanmadığından yazma akışı denenmedi | **BLOCKED** |

Tarayıcı konsolu okundu; HAR/ağ paneli dışa aktarımı alınmadı. Ekran anlık görüntüleri tarayıcı araç çıktısında incelendi, rapor klasörüne kalıcı PNG olarak kaydedilmedi. Bu nedenle tablo yalnız fiilen gözlenen sonuçları kanıtlar; rol bazlı tam E2E veya iş akışı kabulü değildir.

### Bulgu düzeltmesi ve tekrar kontrol

Financial Officer rol sabiti uygulamada `Financial Officer` iken üst menü şablonu `Finance Officer` değerini arıyordu; bu yüzden doğru role ait menü bağlantıları görünmüyordu. Şablondaki rol kontrolü düzeltildi, yalnız web konteyneri yeniden build/restart edildi ve Chrome yenilendi. Finance ve Reports menüleri görünür hale geldi; Reports menüsüyle `/reports` sayfasına gidildi ve yeniden sorgu çalıştırıldı. Veritabanı servisi/volume değiştirilmedi.

Bu devamda rapor dışındaki kaynak/test değişiklikleri: Finans rolü menü düzeltmesi; temsilcinin kendi kulübünün tahsislerini salt okunur listeleyebilmesi için yetki/API/procedure kaynakları; My Club ekranında etkinlik, katılımcı, salon/ekipman tahsisi, bütçe ve gider bölümleri; tahsis ekranında ekipman tahsis listesinin gösterilmesi; ilgili regresyon testleri. Yeni tahsis procedure migration'ı **çalıştırılmadı**. Tarayıcıda yalnız web menü düzeltmesi bulunan build çalıştığından My Club/tahsis UI kaynak değişiklikleri bu canlı tarayıcı çalıştırmasında doğrulanmış sayılmaz.

### Güncel otomatik doğrulama ve durum

- Pytest: **120 passed, 17 skipped, 51 subtests passed**. Skip'ler canlı SQL/fixture bağlantıları olmadığından PASS değildir.
- `node --check` — `my_club.js` ve `allocations.js` geçti; `python -m compileall -q app` geçti; `git diff --check` geçti.
- **Rol başına login/logout: BLOCKED.** **Financial Officer salt okunur tarayıcı ekranları ve yetki sınırları: kısmi PASS.** Temsilci/Koordinatör ekranları ve tüm yazma iş akışları: **BLOCKED**. Genel tarayıcı kabulü **PARTIAL** olarak kalır.

## Etkinlik başvurusu ve kimlik/DB hedefi incelemesi — 14.12.2026

### Kök neden kanıtı ve sınırlar

- `AuthRepository.authenticate()` `dbo.Users` tablosundan `UserID` değerini doğrudan alıyor ve `session["user_id"]` olarak kaydediyor. `CoreManagementRepository` de aynı `connect()` fonksiyonunu ve `SOCIETAS_DB_CONNECTION` hedefini kullanıyor. Kaynakta login için ayrı bir kullanıcı-ID eşleme tablosu yok. Böylece aktif, yeni bir login'de UI'daki numara hangi DB'den geliyorsa etkinlik prosedürlerine de o ID gönderilir.
- Kullanıcının sağladığı SQL kanıtında `Societas.Users` içinde 136 bulunmadığı, UI'da oturum kimliğinin 136 olduğu ve `Societas` içindeki temsilci/rol kayıtlarının başka ID'lerde bulunduğu aktarılıyor. Önceki [Aşama 2 envanterinde](ASAMA_02_VERITABANI_ENVANTERI.md) çalışan web bağlantısının `db/Societas_Import` hedefine gittiği; kurulum ve repo migration'larının `Societas` hedefini kullandığı kaydedilmiş. Bunlar **DB hedefi uyuşmazlığını en güçlü açıklama** yapıyor; ancak 14.12'deki aynı canlı oturumda `DB_NAME()`, server ve `Users(136)` birlikte okunamadı. Bu nedenle `136` numarasının gerçekten `Societas_Import` içinden geldiği veya o oturumun stale cookie olduğu kesinleştirilmiş değildir.
- Kaynakta doğrulanan ikinci sorun: `usp_Event_List`, kulüpte aktif üyeye kulübün kendi yazmadığı taslakları da döndürebiliyordu; `events.js` ise temsilci görünümündeki her taslakta “Başvuruyu Gönder” butonu gösteriyordu. Submit prosedürü kendi yarattığı taslak + aktif kullanıcı + aktif temsilci üyeliği + temsilci rolü koşullarını SQL'de koruyordu; fakat bütün başarısızlıkları 52335'e indirip API de aynı 409 metnini dönüyordu. Bu, ekrandaki başka kişinin/uygunsuz taslağın neden reddedildiğini tanılamayı imkânsızlaştırıyordu.
- 14.12'de `http://127.0.0.1:8080/health/db` isteği zaman aşımına uğradı; Docker API `permission denied` döndürdü. Canlı prosedür tanımı, hedef DB ve gerçek `EventID`/kullanıcı/rol/üyelik eşleşmesi bu nedenle tekrar okunamadı. Kullanıcının verdiği query sonuçları bu raporda bağımsız canlı kanıt olarak sunulmuyor.

### Uygulanan kaynak düzeltmeleri

- `database/schema/03_core_management.sql`: `usp_Event_List` artık her satıra `CanSubmit` hesaplar. `true` için etkin kullanıcı, kendi oluşturduğu taslak, etkin `Representative` üyeliği ve `Club Representative` rolü birlikte gerekir. `usp_Event_Submit` aynı güvenlik koşullarını SQL tarafında tekrar doğrular; ayrıca kullanıcı pasif/yok, rol-üyelik eksik, etkinlik yok, sahiplik uyuşmazlığı, taslak olmayan durum ve eşzamanlı değişiklik için farklı SQL hata kodları verir. Yetkilendirme kontrolü kaldırılmadı veya gevşetilmedi.
- `app/static/js/events.js`: gönderme butonu yalnız `CanSubmit === true` olduğunda görünür. API'de doğrudan POST koruması SQL prosedüründedir; buton güvenlik sınırı değildir.
- `app/routes/core_management.py`: SQL kural hata kodu, endpoint, event ID ve correlation ID geliştirici loguna eklenir; SQL hata metni veya parolalar loglanmaz. Kullanıcıya güvenli durum/mesaj eşlemesi yapılır. Kimliği aktif kullanıcı tablosunda bulunmayan session silinir ve 401 döner; rol/üyelik yokluğu 403, erişilemeyen kayıt 404, geçersiz durum/eşzamanlı değişiklik 409'dur.
- `database/migrations/20261214_event_submit_diagnostics.sql`: prosedür değişiklikleri için transaction kullanan, `Societas` hedefini sabitleyen ve doğrulanmış yedek işaretini zorunlu tutan migration hazırlandı. **Çalıştırılmadı.** Aktif deployment'ın önceki kanıtı `Societas_Import`; kanonik DB kararı ve canlı prosedür karşılaştırması olmadan bu scripti o DB'de çalıştırmak doğru olmaz.
- `tests/test_core_management.py`, `tests/test_core_backend_repair_sql_artifacts.py`, `tests/test_asama07_live_sqlserver.py`: API actor aktarımı ve hata eşleme; SQL/UI `CanSubmit` paritesi; izole A07 DB'de kendi taslağı, başka temsilcinin taslağı, rol/üyelik eksikliği, olmayan/pasif kullanıcı ve taslak olmayan başvuru senaryoları eklendi. A07 canlı testleri opt-in kaldı.

### Doğrulama

- Tam pytest: **123 passed, 19 skipped, 57 subtests passed**. Skip'lerin tamamı izole canlı SQL sunucusu/bağlantısı ve opt-in ayarı gerektiğinden çalıştırılmadı; PASS sayılmaz.
- Hedefli core/authz/artifact testleri ve yeni event-submit testleri: **35 passed, 11 skipped, 30 subtests passed**.
- `events.js` `node --check` geçti; `app` ve `tests` altındaki 41 Python dosyasının syntax taraması 0 hatayla geçti; `git diff --check` geçti (yalnız Windows satır sonu uyarıları).
- Canlı login/SQL, migration, browser form gönderimi veya gerçek kullanıcı verisi üzerinde yazma testi yapılmadı. Genel etkinlik başvurusu E2E durumu **BLOCKED**.

### Devam için güvenli doğrulama sırası

1. DBA/proje sahibi kanonik DB'yi (`Societas` veya `Societas_Import`) yazılı belirlemeli.
2. Aynı uygulama runtime'ında sır göstermeden `DB_NAME()`/`@@SERVERNAME` doğrulanmalı; login yapan ID için yalnız `UserID` ve aktiflik, rol/üyelik ve hedef event için `EventID`, `CreatedByUserID`, `ClubID`, `Status` read-only sorgulanmalı. Bu sonuçlar login bağlantısı ve event repository bağlantısıyla aynı hedefte olmalı.
3. Hedef DB'nin mevcut `usp_Event_List` ve `usp_Event_Submit` tanımları kaynak ve migration ile karşılaştırılmalı. Yedek doğrulandıktan ve migration hedefi buna göre güvenli biçimde hazırlandıktan sonra izole A07 veritabanında migration ve live test çalıştırılmalı.
4. Son olarak yetkili temsilciyle kendi taslağı tarayıcıdan gönderilip listeden yeniden okunmalı; başka kullanıcının taslağı için UI butonu görünmediği ve doğrudan API çağrısının sunucu tarafından reddedildiği doğrulanmalı.

Salt okunur inceleme için aynı uygulama SQL bağlantısında şu sorgular kullanılabilir; `136` ve `8` değerleri olayda belirtilen kullanıcı/event kimlikleridir:

```sql
SELECT DB_NAME() AS database_name, @@SERVERNAME AS server_name;
SELECT UserID, IsActive FROM dbo.Users WHERE UserID = 136;
SELECT u.UserID, r.RoleName, m.ClubID, m.MembershipType, m.IsActive AS MembershipIsActive
FROM dbo.Users u
LEFT JOIN dbo.UserRoles ur ON ur.UserID = u.UserID
LEFT JOIN dbo.Roles r ON r.RoleID = ur.RoleID
LEFT JOIN dbo.ClubMemberships m ON m.UserID = u.UserID
WHERE u.UserID = 136;
SELECT EventID, CreatedByUserID, ClubID, Status FROM dbo.Events WHERE EventID = 8;
```

Bu sorgular `Societas` ve uygulamanın gerçek runtime hedefinde ayrı ayrı çalıştırılıp DB/server başlıklarıyla karşılaştırılmalıdır. Hiçbir parola/hash seçilmez; hiçbir kayıt değiştirilmez.
