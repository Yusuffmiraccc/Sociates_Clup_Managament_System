# Aşama 15 — Entegrasyon ve Test Raporu

İlk teşhis: 2026-12-10  
Canlı tekrar: 2026-12-11

## Önceki oturum teşhisi (2026-12-10)

- `compose.yaml`, web servisini `127.0.0.1:8080` → konteyner `5057` ve SQL Server'ı `127.0.0.1:14335` → konteyner `1433` olarak yayımlıyor. Docker API erişimi izin hatası verdiğinden konteynerlerin fiili port eşlemesi bu oturumda doğrulanamadı.
- Flask kök rotası `/` `{"service":"societas","status":"ok"}` JSON'u döndürüyordu. Bu, sağlık kontrolüne benziyor ve giriş ekranına giden bir ana sayfa davranışı sağlamıyordu. `/health` zaten ayrı JSON sağlık rotasıdır; `/health/db` ise gerçek `SELECT 1` çalıştırır.
- `GET /login` `login.html` şablonunu; CSRF token'lı POST formu ve `static/css/app.css` referansıyla render ediyor. POST işlemi `/login` için `email`, `password`, `csrf_token` ve `next` alanlarını alıyor; hatalı giriş 401, DB doğrulama hatası 503 dönüyor.
- Compose bağlantı dizesi Docker içi servis adı `db,1433`, ODBC Driver 18, `Encrypt=yes`, `Connection Timeout=5` kullanıyor. `TrustServerCertificate=yes` yerel Compose yapılandırmasında mevcut. Compose yapılandırması çözümlendi, fakat canlı DB bağlantısı ve TLS etkisi doğrulanamadı.
- Devam teşhisi: Docker CLI 29.9.2 ve iki context (`desktop-linux`, `default`) bulundu. Seçili `desktop-linux` endpoint'i `npipe:////./pipe/dockerDesktopLinuxEngine`; alternatif `default` endpoint'i `npipe:////./pipe/docker_engine`. Her ikisi de API isteğinde `permission denied` döndürdü. Named pipe adları mevcut, ancak sunucu API'sine erişilemiyor.
- `docker desktop status` Docker Desktop'ın çalışmadığını bildirdi. `docker desktop start` denemesi `SOFTWARE\Docker Inc.\Docker Desktop` kayıt anahtarını bulamadığı için başlayamadı. Docker Desktop süreçleri görünmedi. `wsl --list --verbose` `Wsl/E_ACCESSDENIED` verdi; WSL/servis durumu bu oturumun yetki sınırında okunamadı. Context değiştirilmedi.
- Hem 8080 HTTP istekleri zaman aşımına uğradı hem host `127.0.0.1:14335` TCP kontrolü başarısız. Bu bulgular uygulama kodu hatası değil, Windows Docker Desktop/WSL başlatma veya erişim engelidir; servislerin çalışır durumu bu nedenle kanıtlanamadı.

## Yapılan değişiklikler

- `app/__init__.py`: `/` artık `/login` rotasına yönlendiriyor. JSON sağlık yanıtı `/health` altında kalıyor.
- `tests/test_http_integration.py`: Ana sayfa yönlendirmesi, login HTML/CSRF alanları, CSS, hatalı kimlik bilgileri, `/health` ve 404 için HTTP testleri eklendi.
- `tests/test_backend_stage12.py`: Sağlık testi `/` yerine sağlık sözleşmesi olan `/health` rotasını doğruluyor.

Kimlik doğrulama, rol/yetki, CSRF ve veritabanı yapılandırması değiştirilmedi. Kullanıcının önceden var olan değişiklikleri korunmuştur.

## Test sonuçları

| Test | Komut/yöntem | Sonuç |
|---|---|---|
| Tüm Python testleri (tekrar) | `.venv\Scripts\python.exe -m unittest discover -s tests -v` | PASS — 116 test, 14 canlı SQL Server/A10–A11 koşuluna bağlı test atlandı. |
| HTTP entegrasyon testleri (tekrar) | `.venv\Scripts\python.exe -m unittest discover -s tests -p test_http_integration.py -v` | PASS — 4 test. |
| Uygulama sözdizimi | `.venv\Scripts\python.exe -m compileall -q app` | PASS. |
| Statik JavaScript | `node --check` tüm `app/static/js/*.js` | PASS. |
| Compose çözümleme | `docker compose config --quiet` | PASS. |
| Docker durum/context teşhisi | `docker version`, `docker info`, `docker context ls/inspect`, `docker desktop status/start` | BLOCKED — Docker Desktop çalışmıyor; başlatma kayıt anahtarı bulunamadığı için başarısız, Engine pipe erişimi reddedildi. |
| WSL durumu | `wsl --list --verbose` | BLOCKED — `Wsl/E_ACCESSDENIED`; yönetici/Windows kullanıcı müdahalesi gerekiyor. |
| Docker servis/uygulama logları | `docker compose ps`, `docker compose logs --tail=200 web/db` | BLOCKED — Docker Desktop Engine API erişimi yok. |
| Host HTTP `/` ve `/login` | `Invoke-WebRequest` `127.0.0.1:8080` | BLOCKED — istek zaman aşımı. |
| SQL Server TCP | `Test-NetConnection 127.0.0.1 -Port 14335` | BLOCKED/ulaşılamıyor — TCP bağlantısı kurulmadı. |
| Flask konteynerinden `SELECT 1` ve TLS | Docker içinde gerçek ODBC bağlantısı | BLOCKED — Docker API erişimi yok; TLS el sıkışması gözlenemedi. |
| `git diff --check` | Yerel değişiklik kontrolü | PASS — yalnız mevcut satır sonu dönüşümü uyarıları var. |

İlk tam test koşusunda eski `test_backend_stage12` testi `/` için 200 bekledi ve yeni rota sözleşmesiyle çakıştı. Test, `/health` ve kök yönlendirmesini doğrulayacak şekilde güncellendi; tam paket tekrar çalıştırıldı ve geçti.

## İlk oturumdaki kullanıcı müdahalesi

Bu Windows oturumunda Docker Desktop başlatılamadı; muhtemel eksik/erişilemeyen kurulum kaydı ve WSL erişim reddi nedeniyle yönetici yetkisi dışında müdahale edilmedi. Kullanıcının Docker Desktop'ı Windows arayüzünden kurulu/çalışır duruma getirip WSL2 Engine entegrasyonunun başlatılmasına izin vermesi gerekiyor. Ardından aynı kullanıcı oturumunda `docker desktop status` ve `wsl --list --verbose` kontrol edilmeli. Engine erişimi gelince:

```powershell
docker compose config --quiet
docker compose up -d --build
docker compose ps
docker compose logs --tail=200 web
docker compose logs --tail=200 db
```

Ardından `http://127.0.0.1:8080/` `/login`'e yönlenmeli; `/login` formu göstermeli; mevcut `/health/db` endpoint'i gerçek `SELECT 1` ile DB erişimini doğrulamalıdır. DB entegrasyon testleri yalnız ilgili fixture'lar ve gerekli `SOCIETAS_RUN_*_SQLSERVER_TESTS=1` opt-in ayarlarıyla çalıştırılmalıdır. `TrustServerCertificate=yes` ayarı Compose'ta var; gerçek TLS etkisi bu ortamda test edilmedi. Veri sıfırlayan Compose/volume komutları kullanılmamalıdır.

## İlk oturum sonucu (tarihsel)

**KISMEN BAŞARILI** — Rota düzeltmesi ve tüm çalıştırılabilir birim/HTTP kontrolleri geçti. Docker Desktop başlatılamadığı ve WSL erişimi reddedildiği için konteyner durumu, canlı SQL bağlantısı, gerçek tarayıcı ve TLS el sıkışması doğrulanamadı. Kullanıcı Docker Desktop/WSL erişimini onardıktan sonra canlı kontroller ve 14 atlanan test yeniden çalıştırılmalı.

## 2026-12-11 canlı tekrar

### Canlı servis ve HTTP doğrulaması

- `docker compose config --quiet`: **PASS**.
- `docker compose ps`: **PASS** — `web` ve `db` servisleri `healthy`; `web` host `8080` → konteyner `5057`, `db` host `14335` → konteyner `1433`.
- Servis logları incelendi. SQL Server 2025 RTM-CU11 1433 üzerinde dinliyor ve “ready for client connections” bildiriyor. Logda self-signed/untrusted sertifika uyarısı var.
- `curl.exe -i http://127.0.0.1:8080/login`: **PASS** — HTTP 200, `text/html; charset=utf-8`, 778 bayt.
- Gövde ile `app/templates/login.html` karşılaştırması: **PASS** — Türkçe login başlığı; `POST /login`; `csrf_token`, `next`, `email`, `password` alanları ve giriş düğmesi var.
- HTML’nin CSS referansı `/static/css/app.css`: **PASS** — HTTP 200, `text/css`, 3234 bayt.
- Login HTML’sinde JavaScript `<script>` referansı bulunmuyor: **PASS/N/A** — bu sayfa JS dosyası beklemiyor; JS HTTP isteği yapılmadı.
- `/`: **PASS** — HTTP 302, `Location: /login`. `/health`: **PASS** — HTTP 200, `{"status":"ok"}`. `/health/db`: **PASS** — HTTP 200, `{"database":"available","status":"ok"}`.
- Tarayıcıda görsel doğrulama: **BLOCKED** — Chrome erişilebilirlik aracı adres alanını hedefleyemedi (tıklama bounds’u yok, alan programlı olarak set edilebilir değil). Host HTTP/HTML/CSS kontrolleri tamamlandı.

### SQL Server bağlantısı ve TLS

- Compose’un etkin web bağlantısı ODBC Driver 18, `SERVER=db,1433`, `Encrypt=yes`, `TrustServerCertificate=yes`, 5 saniye timeout kullanıyor. Sırlar rapora yazılmadı.
- `docker compose exec -T web` içinden uygulamanın `app.repositories.participants.connect()` bağlantı katmanıyla gerçek SQL bağlantısı kuruldu ve `SELECT 1` sonucu `1` alındı: **PASS**.
- Mevcut `/health/db` endpoint’i aynı bağlantı katmanını ve `SELECT 1` sorgusunu kullanarak `database=available` verdi: **PASS**.
- SQL Server DMV `encrypt_option=TRUE`: **PASS** — ölçülen SQL oturumu şifreli.
- Aynı ODBC dizesi için geçici `TrustServerCertificate=no` denemesi `SQLSTATE 08001`, `certificate verify failed:self-signed certificate` ile sonuçlandı: **FAIL** — sertifika doğrulaması mevcut yerel sertifikayla geçmiyor. Kalıcı ayar değiştirilmedi. `TrustServerCertificate=yes` şifrelemeyi sağlar ama sertifika kimliğini doğrulamaz; bu geliştirme ortamı varsayımıdır, üretimde güvenilir CA/sertifika zinciri ve `TrustServerCertificate=no` gerekir.

### Test sonuçları

| Kontrol | Komut/yöntem | Sonuç |
|---|---|---|
| Tam Python paketi | `.venv\Scripts\python.exe -m unittest discover -s tests -v` | **PASS** — 116 test, 14 canlı SQL test senaryosu skip. |
| HTTP entegrasyon testleri | `.venv\Scripts\python.exe -m unittest discover -s tests -p test_http_integration.py -v` | **PASS** — 4/4. |
| Uygulama derlemesi | `.venv\Scripts\python.exe -m compileall -q app` | **PASS**. |
| JavaScript sözdizimi | `node --check` tüm `app/static/js/*.js` | **PASS**. |
| Compose | `docker compose config --quiet`; `docker compose ps` | **PASS** — iki servis healthy. |
| DB sorgusu | Web container repository `connect()` + `SELECT 1` | **PASS** — sonuç `1`. |
| TLS şifreleme | SQL Server `encrypt_option` DMV | **PASS** — `TRUE`. |
| TLS sertifika doğrulaması | Geçici `TrustServerCertificate=no` ODBC bağlantısı | **FAIL** — self-signed sertifika güven zincirinde yok. |
| Önceden skip edilen canlı SQL testleri | A06/A07/A09/A10/A11 opt-in testleri | **BLOCKED/SKIPPED (14)** — Compose web ortamında test ve fixture bağlantı değişkenleri yok; test dosyaları image’a kopyalanmamış. A06/A09/A10 için ayrı fixture bağlantısı, A11 için açıkça `Societas_A11_Test` bağlantısı/izole DB, A07 için disposable fixture verisi gerekir. Canlı Societas DB’sinde fixture mutasyon testleri başlatılmadı. |
| Tarayıcı görsel testi | Chrome GUI | **BLOCKED** — UI otomasyonu adres alanına erişemedi. |
| `git diff --check` | Çalışma ağacı | **PASS** — yalnız satır sonu dönüşüm uyarıları. |

Bu tekrar sırasında uygulama, Compose ve veritabanı şeması değiştirilmedi; volume silme/sıfırlama yapılmadı.

## Son durum

**KISMEN BAŞARILI** — Çalışan konteynerler, login HTML/CSS, HTTP health uçları ve uygulama bağlantı katmanından gerçek `SELECT 1` doğrulandı. TLS şifreli fakat sertifika doğrulaması self-signed sertifika nedeniyle geçmiyor. 14 canlı iş akışı SQL testi için fixture bağlantıları/izole test DB’si sağlanmadı; görsel tarayıcı testi de tamamlanamadı. Aşama 15 tamamlandı olarak işaretlenmedi. Üretimden önce güvenilir sertifika zinciri kurup `TrustServerCertificate=no` ile doğrulama; canlı mutasyon testlerini disposable DB ve fixture bağlantılarıyla çalıştırma gerekiyor.

## 2026-12-11 Aşama 15 canlı SQL testlerinin tamamlanması

### İzolasyon ve hazırlık

- Canlı testlerin önceki skip nedenleri: A07/A06/A09/A10/A11 opt-in değişkenleri ve fixture/app bağlantı değişkenleri sağlanmıyordu; test kaynakları ana image içinde değildi. A07 mevcut Societas verisine güvenli olmayan DML yapabildiğinden doğrudan ana veritabanında çalıştırılmadı. A11 testi kesin olarak `Societas_A11_Test` ister.
- Testler yalnız `Societas_A11_Test` adlı ayrı veritabanında ve geçici `societas-a15-test-web` konteynerinde çalıştırıldı. Ana `Societas` veritabanı kullanılmadı; Compose servisleri ve kalıcı volume'lar korunmuştur. A06'nın yalnız `CODEX_A06_20261125` etiketli fixture kayıtları test öncesi/sonrası izole veritabanında temizlenip yeniden oluşturuldu.
- Düzeltmeler: A06 fixture kullanıcılarının parola özeti test parolasıyla eşleştirildi; A06 Flask test sırrı mevcut yeterli uzunluktaki uygulama sırrından alındı; A07 testleri eski olmayan `dbo.usp_Event_Cancel` prosedürünü doğru parametrelerle çağırıyor; A09 konteyner adı `SOCIETAS_LIVE_WEB_CONTAINER` üzerinden yapılandırılabiliyor.
- SQL fixture/şema hazırlığı yalnız izole test veritabanına uygulandı. Sertifika/TLS ayarı değiştirilmedi. Sırlar rapora alınmadı.

### Daha önce atlanan 14 canlı senaryonun sonucu

| Alan | Test | Sonuç |
|---|---|---|
| A07 | `test_k5_daily_two_event_limit_cancelled_slot_and_scope` | **PASS** |
| A07 | `test_k5_concurrent_last_approval_serializes` | **PASS** |
| A07 | `test_k6_requires_active_club_hall_and_valid_time` | **PASS** |
| A07 | `test_k7_exact_budget_rejection_rejected_spend_and_rollback` | **PASS** |
| A07 | `test_k7_rejected_spend_excluded_and_unpaid_approval_consumes_budget` | **PASS** |
| A07 | `test_k8_only_approved_events_accept_expenses` | **PASS** |
| A07 | `test_k9_capacity_boundary_cancelled_slot_and_concurrency` | **PASS** |
| A07 | `test_k10_partial_nested_boundaries_cancellation_duplicates_and_users` | **PASS** |
| A07 | `test_k10_concurrent_overlapping_registrations_serialize` | **PASS** |
| A06 | `test_live_budget_expense_approval_payment_and_authorization` | **PASS** — web test konteynerinden, A06 fixture temizliği/yeniden kurulumu sonrasında 1/1. |
| A09 | `test_a09_http_sql_file_and_handover_acceptance` | **PASS** — yalıtılmış web konteynerine HTTP ile; upload/download, reddetme, görev ve devir senaryoları. |
| A10 | `test_signed_actor_write_rollback_and_direct_impersonation_denial` | **PASS** |
| A10 | `test_app_login_has_no_direct_audit_storage_permissions` | **PASS** |
| A11 | `test_reports_security_boundaries_and_transactional_rollback` | **PASS** — `Societas_A11_Test` üzerinde. |

A07 canlı paketi 9/9; A06 1/1; A09 1/1; A10 2/2; A11 1/1 geçti. A06'nın önceki bir tekrarında izole DB'deki eski A06 bütçe fixture'ı nedeniyle 201 yerine 200 gözlendi (**FAIL**); yalnız test etiketli fixture'lar temizlenip kurulduktan sonra nihai tekrar **PASS** oldu. Başarısız gözlem gizlenmedi ve test beklentisi gevşetilmedi.

### Ayrı istenen regresyon kontrolleri

| Kontrol | Komut | Sonuç |
|---|---|---|
| Tam Python paketi | `.venv\Scripts\\python.exe -m unittest discover -s tests -v` | **PASS** — 116 test; standart koşuda 14 opt-in canlı test skip. Bu skip'ler yukarıda ayrı canlı koşuda çalıştırıldı. |
| HTTP entegrasyon paketi | `.venv\Scripts\\python.exe -m unittest discover -s tests -p test_http_integration.py -v` | **PASS** — 4/4. |
| Compose çözümleme | `docker compose config --quiet` | **PASS**. |
| Servis durumu | `docker compose ps` | **PASS** — web ve db `healthy`. |
| Değişiklik boşluk kontrolü | `git diff --check` | **PASS** — satır sonu CRLF uyarıları dışında hata yok. |
| TLS şifrelemesi | Canlı SQL oturumunda `encrypt_option=TRUE` | **PASS** — trafik şifreli. |
| TLS sertifika doğrulaması | Aynı uçta `TrustServerCertificate=no` ile deneme | **FAIL** — SQL Server self-signed sertifikası doğrulanamadı (`SQLSTATE 08001`, certificate verify failed). Yapılandırma talimat gereği değiştirilmedi. |
| Tarayıcı görsel kontrolü | GUI tarayıcı | **BLOCKED** — otomasyon adres çubuğuna erişemedi; HTTP/HTML/CSS kontrolleri geçerli. |

SQL testi sırasında Docker Engine API'ye sandbox'tan erişim ilk denemede reddedildi; onaylı komutlarla mevcut servisler incelendi ve test konteyneri kullanıldı. Ana Compose servisleri test sonunda `healthy`. Salt okunur katalog sorgusu `Societas` ve `Societas_A11_Test` veritabanlarının mevcut olduğunu doğruladı.

### Bu aşamada değişen dosyalar

- `database/tests/06_setup_finance_test_data.sql`
- `tests/test_asama07_live_sqlserver.py`
- `tests/test_finance_live_sqlserver.py`
- `tests/test_corporate_memory_live_sqlserver.py`
- `docs/reports/ASAMA_15_INTEGRASYON_TEST_RAPORU.md`

Çalışma ağacındaki diğer değişiklikler bu aşamadan önce mevcuttu; onlara müdahale edilmedi. Compose/TLS dosyası değiştirilmedi, ana veritabanı sıfırlanmadı ve volume silinmedi.

## Güncel sonuç

**KISMEN BAŞARILI — 14/14 canlı SQL senaryosu ve 116 Python + 4 HTTP regresyon testi geçti.** Canlı SQL işlevselliği ve izolasyon doğrulandı. Aşama 15'i üretim güvenliği açısından tamamen kapatmıyorum: TLS şifrelemesi açık olsa da sunucu sertifikasının güven zinciri doğrulanmıyor ve tarayıcıda görsel kontrol tamamlanamadı. Sertifika yapılandırması bu görev kapsamında değiştirilmedi.


## 2026-12-11 — A07 izole test ortamı, TLS ve güvenlik tekrar doğrulaması

### A. Düzeltilen sorunlar

- **A07 canlı testleri atlanıyordu:** opt-in flag kapalıydı; A07 SQL Server örneğinde başlangıçta yalnız sistem veritabanları vardı. Tam kurulum betiği A07 testleri için gereksiz A08–A12 şemasını da kuruyor ve ortak finans izin şablonunda DBA tarafından değiştirilecek DOMAIN\SocietasFinanceApp yer tutucusu bulunuyordu.
  - Yalnız A07'nin gereken A01–A07 şema/seed zincirini kuran [setup_a07_test_database.py](../../scripts/setup_a07_test_database.py) eklendi. Betik sadece a07-db,1433 DNS hedefine, CA ve sunucu adını doğrulayan ODBC 18 bağlantısıyla çalışıyor: Encrypt=yes;TrustServerCertificate=no;HostNameInCertificate=db. Yalnız boş test örneğinde Societas yaratıyor; işaretli A07 DB'de kaldığı yerden idempotent sürdürmeye izin veriyor; tanımadığı DB'yi sahiplenmiyor.
  - SocietasA07TestRunner test login'i sysadmin, db_owner, db_datareader, db_datawriter, DDL veya security rolü almıyor. Uygulama prosedür rolüne ek olarak testin doğrudan kullandığı A07 tablolarına ve prosedür/fonksiyona ayrı SocietasA07TestRole üzerinden nesne bazlı hak veriliyor. Test SQL Server'ında gerçek sorgu ve stored procedure erişimiyle doğrulandı.
- **A07 test fixture'ları geliştirme verisine bağlıydı ve kesilen koşuda kalıntı bırakabilirdi:** testler artık koordinatör, katılımcılar ve event type dahil kendi sentetik fixture'larını oluşturuyor. Suite'e sabit, yalnız A07'ye ait etiket ve SQL session application lock eklendi. Başlangıçta eski etiketli kayıtları, test sonunda da güncel fixture'ları tek transaction içinde temizliyor; ilişkili ödemeler önce siliniyor. LIKE joker karakteri kullanmayan etiket eşleşmesi gerçek kullanıcı/kulüp adlarına taşmıyor. Test sonrası Users/Clubs/Events/Halls/EventTypes etiket sayıları 0 doğrulandı.
- **Yetkilendirme varsayılanı açıktı:** korumalı blueprint'lerde eşleştirilmemiş endpoint rol politikası bulamazsa önceki kod erişimi geçiriyordu. Mevcut bütün korumalı endpoint'lere açık rol politikaları eklendi; politikası olmayan korumalı uçlar artık varsayılan olarak 403 alıyor. [test_authorization.py](../../tests/test_authorization.py) buna regresyon testi içeriyor; korumalı route haritasında eşleşmeyen uç kalmadı.
- **A07 TLS ve yerel secret uyumu:** mevcut SAN=DNS:db sertifika/anahtarı yalnız A07 SQL konteynerine kuruldu; ana SQL konteynerine dokunulmadı. Test server logu sertifikanın yüklendiğini doğruladı. Çalışan A07 örneğinin SA değeri ile .env A07 test değeri farklı bulunduğundan, yalnız Git dışı .env içindeki A07 test girdisi çalışan örnekle eşitlendi; parola hiçbir çıktıya yazılmadı. Test runner parolası da yalnız .env içinde tutuluyor.

### B. Test sonuçları

| Kontrol | Sonuç |
|---|---|
| Normal Python paketi: .venv/Scripts/python.exe -m pytest -q | **PASS** — 103 passed, 14 skipped, 21 subtests passed. 1 adet PytestCacheWarning (.pytest_cache yolu zaten mevcut; testleri etkilemedi). 14 skip opt-in A06/A07/A09/A10/A11 canlı testlerinden oluşuyor; A07 ayrıca aşağıda canlı çalıştırıldı. |
| A07 canlı SQL: python -m pytest -q -p no:cacheprovider tests/test_asama07_live_sqlserver.py (yalıtılmış runner içinde) | **PASS** — 9/9, 14.84 saniye. ODBC Driver 18, a07-db,1433, HostNameInCertificate=db, TrustServerCertificate=no, özel test login'i. |
| HTTP entegrasyon: .venv/Scripts/python.exe -m pytest -q -p no:cacheprovider tests/test_http_integration.py | **PASS** — 4/4. |
| Diğer canlı gruplar A06/A09/A10/A11 | **BLOCKED / bu turda çalıştırılmadı** — bu turda yalnız A07 için minimum schema ve fixture hazırlandı. A06/A09/A10/A11 için ayrı yalıtılmış, gerekli her aşama şeması ve fixture bağlantısı yoktu. Mevcut Societas_A11_Test veritabanı bu talimat kapsamında değiştirilmedi; standart pakette skip'ler başarılı sayılmadı. |
| app ve scripts compileall, JavaScript node --check | **PASS**. |
| Ana ve A07 docker compose config --quiet | **PASS**. |
| git diff --check | **PASS** — satır sonu CRLF uyarıları dışında sorun yok. |
| Ana web /, /health, /health/db, /login, login CSS | **PASS** — 302, 200, 200, 200 ve CSS 200. /login 778 bayt. |
| Ana web bağlantısı | **PASS** — ODBC 18, SocietasAppLogin, DB_NAME()=Societas, SELECT 1 sonucu 1. Etkin ayarlar Encrypt=yes;TrustServerCertificate=no; uygulama bağlantısı TLS sertifika kontrolü geçmeden kurulamaz. |
| A07 TLS | **PASS** — gerçek A07 SQL oturumuna TrustServerCertificate=no ve HostNameInCertificate=db ile bağlanıldı; zincir ve SAN doğrulandı. |
| Servis ve loglar | **PASS** — ana web/db ve A07 SQL healthy; HTTP/DB logları incelendi. |

### C. Veritabanı ve Docker güvenliği

- Ana Societas ve Societas_A11_Test ONLINE; SQL katalog sorgusunda her ikisinin önceki oluşturulma tarihleri korundu. AUTO_CLOSE=ON nedeniyle son bağlantı kapanınca SQL Server logunda görülen DeleteDbName satırları geçici katalog kapanışıdır; kalıcı DROP/oluşturma yapılmadı. Veritabanı seçenekleri değiştirilmedi.
- A07 için yalnız societas-a07-test-data volume'u kullanıldı; societas-sql-data korundu. Volume silme, veritabanı sıfırlama veya orphan temizleme komutu kullanılmadı. A07 konteyneri ve volume'u test sonrası çalışır durumda bırakıldı. Yalnız geçici, salt-okunur kaynak mount'lu pytest runner konteyneri kaldırıldı.
- SQL Server anahtarı A07 SQL konteynerindeki mssql:mssql, 0400 dosyasıdır. Uygulama konteynerinde .key veya server.crt bulunmadı. certs/dev/ca.key ve server.key .gitignore tarafından dışlanıyor; git ls-files certs/dev boş. .dockerignore build'e yalnız CA sertifikasını geçiriyor; CA da Git'e eklenmemiş.

### D. Bu turda değiştirilen proje dosyaları

- [app/authorization.py](../../app/authorization.py) — korumalı uçlarda varsayılan ret ve açık okuma politikaları.
- [tests/test_authorization.py](../../tests/test_authorization.py) — eşleşmeyen endpoint için 403 regresyon testi.
- [tests/test_asama07_live_sqlserver.py](../../tests/test_asama07_live_sqlserver.py) — sentetik fixture, session lock ve kesinti sonrası güvenli temizleme.
- [scripts/setup_a07_test_database.py](../../scripts/setup_a07_test_database.py) — yeni, yalnız izole a07-db hedefli kurulum/doğrulama betiği.
- [.env.example](../../.env.example) — A07 test SA ve runner parola girdileri.
- Bu rapor — güncel canlı sonuçlar ve engeller.
- Git tarafından izlenmeyen .env içinde A07 test parolaları ayarlandı/eşitlendi; sır değeri rapora veya çıktılara yazılmadı.

Önceden mevcut diğer kullanıcı değişiklikleri, ana compose.yaml, ana veritabanı şeması ve Societas_A11_Test değiştirilmedi. A07 Compose dosyası önceden mevcuttu; değiştirilmedi.

### E. Kalan işler ve durum

- A06/A09/A10/A11 canlı SQL paketleri, kendi ayrı disposable test DB'leri ve fixtures hazırlanmadığı için **BLOCKED / NOT RUN**; bunlar normal pytest skip sayısına dahil. Sonraki turda her grubun en az gerekli şeması ve özel fixture'ı ayrı test örneğine kurulmalı.
- Tam normal regresyon ve A07 canlı suite geçti. Bu turda sertifika doğrulama gevşetilmedi; ana web ile A07 ODBC bağlantıları TrustServerCertificate=no ile geçti.

**Sonuç: A07 izolasyonu, 9 canlı A07 testi, TLS ve normal/HTTP regresyon kriterleri PASS. A06/A09/A10/A11 canlı testleri bu turda çalıştırılmadığından tüm proje canlı entegrasyon grupları tamamlandı denmiyor.**
