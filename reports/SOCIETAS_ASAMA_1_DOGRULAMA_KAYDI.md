# SOCIETAS — Aşama 1 Doğrulama Kaydı

**Tarih:** 12.12.2026 (Europe/Istanbul)  
**Çalışma ortamı:** Windows, depo kökü `D:\Projects\Sociates Clup Managament System`, mevcut `.venv` (Python 3.14).  
**Sonuç:** **AŞAMA 1 AÇIK** — canlı SQL Server kabulü yapılamadı.

## Servisler ve hedef

- `compose.yaml` içinde uygulama servisi `web` (host `127.0.0.1:8080` → container `5057`); ana SQL servisi `db` (host portu `.env` ile `14335` varsayılanı → container `1433`). Compose bağlantı ayarı `SERVER=db,1433`, veritabanı adı `DB_NAME`; `.env` içindeki ad `Societas` olarak okundu. Gizli değerler kayda alınmadı.
- `compose.a07-test.yaml` içindeki `a07-db`, ayrı A07 test SQL instance'ıdır (host port `14336`, ayrı `societas-a07-test-data` volume). Ana uygulama hedefi olarak değerlendirilmedi.
- `docker compose config --quiet` başarılı. `docker compose ps`, `docker ps` ve A07 Compose servis durumu sorguları Docker Desktop Linux engine named pipe'ına erişim reddi (`permission denied`) nedeniyle başarısız; container çalışma/sağlık durumu doğrulanamadı.
- Compose, ODBC Driver 18 için `Encrypt=yes;TrustServerCertificate=no` ayarlıyor. Bu, şifreleme ve sertifika doğrulamasını talep eden yapılandırmanın statik kanıtıdır; başarılı TLS el sıkışması veya sunucu sertifika zinciri doğrulaması kanıtı değildir.

## SQL ve HTTP kanıtı

- Gerçek SQL istemcisiyle `(localdb)\MSSQLLocalDB` üzerinde salt okunur `SELECT 1 AS connection_test` ve hedef metadata sorgusu denendi. Bağlantı kurulamadı: ODBC Driver 17 `Login timeout expired` ve “server not found or not accessible” bildirdi. Sonuç kümesi alınmadı; `SELECT 1` kabulü geçmedi. Bu LocalDB denemesi Compose hedefi `db` ile aynı hedef olarak varsayılmadı.
- Uygulama kodundaki `/health/db`, uygulamanın `connect()` fonksiyonuyla bağlantı açıp gerçek `SELECT 1` çalıştırıyor. Yerel geçici Flask sunucusunda `/login` **HTTP 200**, `/health/db` **HTTP 503** (`status=error`, `database=unavailable`) döndü. Kimlik doğrulama yapılmadı.
- Yerel portlarda önceden çalışan uygulama tespit edilmedi; HTTP kontrolü geçici, rastgele localhost portunda yapıldı ve sunucu isteğin ardından kapatıldı.

## Regresyon kontrolleri

- `docker compose config --quiet`: başarılı.
- `python -m unittest discover -s tests -v`: **117 test**, **103 geçti**, **14 atlandı**, **0 başarısız**. Atlananlar canlı SQL kabulleridir; başarılı sayılmadılar.
- Python AST sözdizimi kontrolü (`app/` ve `tests/`): **38 dosya, geçti**. `compileall -q app tests` denemesi `tests\\.pytest_cache` yolunu listeleyemedi uyarısı verdi; bu nedenle bağımsız, pycache yazmayan AST kontrolü esas alındı.
- `node --check` tüm `app/static/js/*.js`: **8 dosya, geçti**.
- `git diff --check`: geçti; mevcut değişmiş dosyalara ilişkin Git LF→CRLF uyarıları dışında whitespace hatası yok.
- Önceden mevcut 14 canlı SQL testi; doğru, izole test DB'si ve Docker/SQL erişimi olmadan çalıştırılmadı.

## Dosyalar ve düzeltmeler

- Bu doğrulama kaydı eklendi: `reports/SOCIETAS_ASAMA_1_DOGRULAMA_KAYDI.md`.
- Uygulama, Compose veya veritabanı dosyalarında düzeltme yapılmadı; canlı SQL bağlantısı ve çalışan container durumu olmadan güvenli bir düzeltme saptanmadı.
- Başlangıçta çalışma ağacında çok sayıda kullanıcı değişikliği mevcuttu; bunlar korunmuştur.
- İstenen resmi gereksinim DOCX/PDF/TXT dosyaları depoda bulunamadı; mevcut denetim raporu ve Compose/README/kaynak/testler incelendi.

## Kabul tablosu

| # | Ölçüt | Durum | Kanıt |
|---|---|---|---|
| 1 | Doğru Compose servisi ve SQL hedefi | **DOĞRULANAMADI** | Statik hedef `web` → `db:1433 / Societas`; gerçek container durumu Docker API izni nedeniyle alınamadı. `a07-db` ayrı test hedefidir. |
| 2 | Gerçek DB bağlamı doğrulandı | **DOĞRULANAMADI** | SQL Server'a bağlantı yok; `@@SERVERNAME` / `DB_NAME()` sonucu alınmadı. |
| 3 | Gerçek `SELECT 1 AS connection_test` sonucu `1` | **BAŞARISIZ** | LocalDB sorgu denemesi timeout verdi; sonuç kümesi yok. Uygulama sağlık sorgusu da 503 verdi. |
| 4 | Uygulamanın gerçek DB bağlantısı doğrulandı | **BAŞARISIZ** | `/health/db` gerçek sorguyu çalıştırmaya çalıştı ve DB'yi erişilemez bildirdi. Compose hedefiyle çalışan uygulama örneğinin bağlantısı doğrulanamadı. |
| 5 | `/login` HTTP 200 | **GEÇTİ** | Yerel uygulama örneğinden HTTP 200. |
| 6 | `/health/db` HTTP 200 | **BAŞARISIZ** | Yerel uygulama örneğinden HTTP 503, veritabanı unavailable. |
| 7 | TLS ve sertifika davranışı | **DOĞRULANAMADI** | Compose statik olarak `Encrypt=yes`, `TrustServerCertificate=no`; başarılı TLS/sertifika el sıkışması kanıtı yok. |
| 8 | İlgili regresyon testleri | **GEÇTİ** | 117 test: 103 geçti, 14 canlı SQL testi atlandı, başarısız yok; Compose, Python syntax, 8 JS kontrolü ve diff-check geçti. Canlı SQL kapsamı tamamlanmadı. |
| 9 | Değişiklikler uygulamayı/veriyi bozmadı | **GEÇTİ** | Bu çalışma için DB veya uygulama kaynak değişikliği yok; login ve yerel regresyonlar başarılı. DB verisine dokunulmadı. |
| 10 | Aşama 1 ilerleme kaydı güncellendi | **GEÇTİ** | Bu kayıt eklendi. |

## Açık engeller ve en küçük sonraki işlem

1. Docker Desktop/Engine erişilebilir olmalı ya da doğru hedefe erişilebilir, açıkça izole edilmiş bir test SQL Server sağlanmalı. Docker API şu anda named pipe izin hatası veriyor; LocalDB bağlantısı timeout veriyor.
2. Uygulamanın hedefiyle aynı SQL Server ve `Societas` DB bağlamında salt okunur `SELECT 1 AS connection_test`, `@@SERVERNAME`, `DB_NAME()` çalıştırılmalı; ardından `/health/db` 200 ve gerçek TLS sertifika el sıkışması doğrulanmalı.
3. 14 canlı SQL kabul testi yalnızca veriden izole ve doğru hedef olduğu doğrulanmış test veritabanı üzerinde çalıştırılmalı. Mevcut DB'ye fixture/migration uygulanmadı.
4. Resmi PDF/DOCX/TXT kaynakları eksik; resmi gereksinim izlenebilirliği bu oturumda doğrulanamadı.

**Karar:** En az bir zorunlu ölçüt başarısız veya doğrulanamadığı için **AŞAMA 1 KAPATILMADI**.  
**Sonraki aşamaya geçiş:** **AŞAMA 1 AÇIK — AŞAMA 2'YE GEÇİLMEYECEK**.

---

# 2026-12-12 — Canlı ortam ve kabul kanıtı güncellemesi

Bu son ek, üstteki önceki erişim hatası notlarını tarihsel kayıt olarak korur. Sonraki salt okunur incelemeler ve izole canlı testler Docker Engine üzerinden erişilebildiğinde tamamlandı. Bu belge tek başına eski sonuçların silindiği anlamına gelmez; aşağıdaki yeni kanıt, önceki engellenmiş gözlemlerden daha yenidir.

## Güncel ortam ve DB hedefleri

- `web`, `db` ve `a07-db` konteynerleri denetim sırasında `healthy` idi. Host eşlemeleri: web `127.0.0.1:8080→5057`, ana SQL `127.0.0.1:14335→1433`, A07 SQL `127.0.0.1:14336→1433`.
- Ana uygulama içinden `/login` **200**, `/health/db` **200**. Sağlık sorgusu gerçek SQL `SELECT 1` çalıştırdı ve sonuç `1` oldu; çalışma hedefi `@@SERVERNAME=791d7003e40e`, `DB_NAME()=Societas`, login `SocietasAppLogin`.
- Compose bağlantısı ODBC Driver 18 ve `Encrypt=yes;TrustServerCertificate=no` kullanıyor. Canlı istekle bağlantı başarılı oldu. Yapılandırma şifreleme talep ediyor ve sertifika doğrulamasını atlamıyor; ayrı bir PKI zinciri raporu çıkarılmadığından sertifikanın dış güven zinciri burada ayrıca doğrulanmış sayılmıyor.
- A07 ayrı SQL instance'ı `@@SERVERNAME=1201c4aa1805`, `DB_NAME()=Societas`; `dbo.A07TestSetupMarker` beklenen yalıtılmış test işaretini içeriyor. Ana ve A07 server ID'leri farklıdır. A07 runner sysadmin değildir; 13 beklenen tablo ve gerekli izinler test öncesi doğrulandı.
- `docker compose config --quiet` ve `docker compose -f compose.a07-test.yaml config --quiet`: ikisi de geçti.

## Canlı entegrasyon testleri

Tüm canlı gruplar ana veritabanından ayrı açık test hedeflerine bağlandı. A07: 9/9; A06 finans: 1/1; A09 kurumsal hafıza: 1/1; A10 audit: 2/2; A11 raporlama: 1/1. Toplam **14 geçti, 0 başarısız, 0 atlandı**. Benzersiz etiketli fixture kayıtları test sonrası kontrol edildi ve sıfır kaldı. A06'nın `USE Societas` fixture'ı yalnızca test koşusunda bellekte `Societas_A11_Test` hedefine yöneltildi; ana DB'ye fixture yazılmadı.

A09 E2E test kancası Docker CLI'ye bağlı olduğu için izole geçici web sürecinde aynı storage-root davranışıyla çalışacak şekilde test dosyası iyileştirildi; varsayılan Docker davranışı korundu. A09 canlı test yeniden çalıştırıldığında dosya/SQL/devir akışı geçti ve ilgili fixture tabloları temiz kaldı.

## Son statik ve regresyon sonucu

- `.venv\Scripts\python.exe -m unittest discover -s tests -v`: **118 test, 104 geçti, 14 atlandı, 0 başarısız**. Atlanan 14, opt-in canlı testlerdir; bunlar ayrıca yukarıda bağımsız biçimde 14/14 canlı geçti.
- Python AST parse: app/tests altında 38 dosya başarılı. JavaScript `node --check`: dokuz dosya başarılı. Compose ana ve A07 yapılandırmaları geçti.
- Son `git diff --check`: başarılı, whitespace hatası yok. Git yalnız mevcut çalışma ağacındaki LF→CRLF dönüşümü uyarılarını verdi.

## Canlı katalog gözlemi

SQL Server 2025 ana `Societas` DB: 29 kullanıcı tablosu, 63 stored procedure, 32 trigger, 3 scalar SQL function; canlı katalogda view sayısı sıfırdı. 49 FK ve 38 check constraint etkin/güvenilir; 45 unique index ve 3 filtered index. Bu sayılar kaynak tanımıyla eşit değildir. `fn_ClubAvailableBudget` ve `fn_AuditHmacSha256` kaynakta görülür; üçüncü canlı fonksiyonun anlamı ve gereksinime uygunluğu doğrulanamadı. Resmî kaynaklar olmadan üçüncü gerekli fonksiyonun karşılandığı kabul edilmez.

Canlı kullanıcı tablosu satır sayıları: AuditLogs 29, AuditSigningKeys 1, ClubBudgets 1, ClubDecisions 0, ClubDocuments 0, ClubMemberships 1, Clubs 1, ClubTasks 0, CollaborationClubs 0, Collaborations 0, CollaborationTasks 0, Equipment 2, EquipmentAllocations 3, EventParticipants 0, Events 7, EventTypes 3, ExpenseRequests 0, HallAllocations 2, Halls 2, HandoverDecisions 0, HandoverDocuments 0, HandoverTasks 0, ManagementHandovers 0, Payments 0, ResourceAllocationAudit 701, Roles 3, sysdiagrams 0, UserRoles 2, Users 2. Tanım/işlem sınıflandırması ve alt sınırlar resmi gereksinim dosyaları olmadan kesinleştirilemedi; üretim DB'sine toplu seed eklenmedi.

## My Club uygulama değişikliği

`/my-club` sayfası, Club Representative rolüne sınırlandırılmış UI ile eklendi. Mevcut kulüp ve üye API'lerini çağırıp oturum kullanıcısına ait etkin üyeliği gösterir; kullanıcı girdilerini DOM'a metin olarak ekler. Yetki birim testi Financial Officer için 403, Club Representative için 200; core management sayfa testi login yokken yönlendirme, giriş varken 200 doğruladı. Güncel standart suite geçti. Canlı tarayıcı E2E bu oturumda yapılmadı; My Club'ın canlı DB ve tarayıcıyla uçtan uca doğrulaması açık kalıyor.

## SQL Server 17836

Canlı error log'da 14 adet 17836 kaydı (mevcut ve bir arşiv logu) incelendi. Son görülen olay 12.12.2026 11:43:56 UTC; istemci `172.18.0.1`, ProcessInfo `Logon`, Severity 20, State 17. Olay pencereleri yakınında aynı gateway adresinden başarılı web HTTP istekleri gözlendi, ancak bu korelasyon hatalı TDS istemcisinin kimliğini kanıtlamaz. Kök neden belirlenmedi ve “çözüldü” denmiyor. Yalnızca incelenen aralıkta daha yeni kayıt görülmedi.

## Teslim belgeleri ve kabul kararı

`Benioku.txt`, `database/ERD_SOCIETAS_GUNCEL.md` ve bu kayda dayalı Word raporu eklendi/güncellendi. Resmî gereksinim DOCX/PDF/TXT kaynakları depoda bulunmadığı için gereksinim maddelerine izlenebilir eşleştirme yapılamıyor. Temiz kurulum SQL Server 2016 veya boş canlı instance üzerinde çalıştırılmadı; SQL Server 2016 uyumluluğu da kanıtlanmadı. A08 için ayrıca canlı kabul testi ve yedi ekranın tamamı için tarayıcı E2E kanıtı yoktur.

**Nihai karar: AŞAMA 1 AÇIK — AŞAMA 2'YE GEÇİLMEYECEK.** Zorunlu gereksinimler, canlı My Club uçtan uca, A08 kabulü, üçüncü SQL fonksiyonunun anlamı, temiz kurulum ve SQL Server 2016 uyumluluğu kanıtlanmadan tamamlandı ilan edilemez.

---

# 2026-12-12 — Faz 1 yeniden denetim eki

Bu ek, önceki tarihli gözlem ve sonuçları silmez. Aşağıdaki “bugünkü” sonuçlar 12.12.2026 tarihinde yeniden çalıştırılan kontrollerdir; önceki raporda bulunan canlı kanıtlar tarihsel kanıt olarak ayrıca belirtilmiştir.

## 1. Proje ve Faz 1 kapsamı

Bu denetim yalnızca Faz 1 doğrulamasını kapsar. Faz 2 veya daha sonraki aşamalara geçilmedi; yeni özellik veya uygulama kodu yazılmadı.

## 2. Denetim tarihi ve ortam

- Tarih: 12.12.2026, Windows çalışma ortamı, depo `.venv` Python 3.14.
- Git çalışma ağacında uygulama, Compose, test ve dokümantasyon dahil çok sayıda önceden mevcut kullanıcı değişikliği bulunuyor. Denetim bunların üzerine yazmadı.
- İstenen resmî `Societas_Proje_Gereksinimleri_ve_Asamalari.docx`, `Database_Project_2026-2027.pdf` ve `Aşama 1 Planı.txt` dosyaları depo dosyalarında bulunamadı. Önceki kayıtlar ve Aşama 15 raporu bulundu ve okundu. Resmî Faz 1 gereksinimleri olmadığı için madde metinleri, kimlikleri veya kapsamı uydurulmadı.

## 3. Resmî gereksinim eşleştirmesi

| Gereksinim | Doğrulama / kanıt | Durum | Eksik işlem ve veri etkisi |
|---|---|---|---|
| Resmî Faz 1 gereksinimleri ve kabul maddeleri | Depoda üç resmî kaynak dosya adıyla arama; bulunamadı. Mevcut doğrulama kaydı ve Aşama 15 raporu ikincil kaynaktır. | **BLOCKED** | Resmî kaynak dosyalarına erişim gerekli. Resmî maddeler olmadan tam izlenebilirlik tablosu üretilemez; DB/veri etkisi yok. |
| Diğer Faz 1 maddeleri | Kaynak plan yok; bu nedenle özgün gereksinim metni ve toplam madde sayısı bilinmiyor. | **NOT TESTED** | Kaynak plan geldikten sonra her özgün madde ayrı eşleştirilmeli. Kapsam veya veri etkisi bu kanıttan belirlenemez. |

Bu eşleştirme tablosu tam resmî gereksinim matrisi değildir; resmî kaynak eksikliğinin kendisini kaydeder.

## 4. Docker servisleri ve veritabanı hedefi

- `docker compose config --quiet`: **PASS**. `docker compose -f compose.a07-test.yaml config --quiet`: **PASS**.
- `compose.yaml` statik olarak `web` uygulamasını `db:1433` SQL servisine ve `Societas` adlı DB’ye yönlendiriyor; ana host eşlemesi varsayılan `14335`. `a07-db`, `compose.a07-test.yaml` içindeki ayrı test servisi ve `14336` host portudur.
- Bugünkü `docker compose ps` ve `docker ps` sorguları Docker Desktop Linux Engine named pipe erişim hatası (`permission denied`) verdi. Servislerin güncel çalışır/healthy durumu doğrulanamadı.
- Bugünkü localhost TCP kontrollerinde 8080, 14335 ve 14336 portlarının hiçbiri bağlantı kabul etmedi (timeout). Bu, servisin kesin olarak kapalı olduğunun kanıtı değildir; bu oturumdan erişilebilir olmadıklarını gösterir.

## 5. Gerçek SQL bağlantısı ve TLS

- Bugün uygulamanın hedefindeki SQL Server’a bağlanılamadı; `SELECT 1 AS connection_test`, `@@SERVERNAME`, `DB_NAME()` veya veritabanı katalog sorguları bugünkü koşuda çalıştırılamadı. Docker API erişimi yok ve host SQL portu yanıt vermedi.
- Önceki Aşama 15 raporunun 2026-12-11 tarihli son eki, web bağlantısından `DB_NAME()=Societas` ve `SELECT 1` sonucunu `1` olarak kaydetmiş; `Encrypt=yes;TrustServerCertificate=no` ile bağlantı/TLS sertifika kontrolünün geçtiğini belirtmişti. Bu, o tarihli tarihsel kanıttır; bugünkü bağlantının çalıştığını göstermez.
- Aynı Aşama 15 raporunun daha eski 2026-12-11 bölümlerinde `TrustServerCertificate=yes` ve self-signed sertifika doğrulama hatası yazıyor. Raporun kendi içinde TLS konusunda tarihli, çelişkili gözlemler vardır; daha sonraki ek `no` ile başarılı bağlantı bildirse de bugünkü doğrulama bunu yeniden teyit edemedi. Güncel Compose kaynağı `Encrypt=yes;TrustServerCertificate=no` içeriyor.
- Bugünkü canlı bağlantı/TLS durumu: **BLOCKED**. Bu görevde TLS ayarı değiştirilmedi.

## 6. HTTP sağlık kontrolleri

- Bugün yerel uygulama örneği geçici bir localhost portunda açıldı; örnek isteklerden sonra kapatıldı.
- `/login`: **HTTP 200**.
- `/health/db`: **HTTP 503**, JSON `status=error`, `database=unavailable`. Endpoint kodu gerçek DB bağlantısıyla `SELECT 1` yürütüyor.
- Bu yerel örnekteki sonuç, Compose içindeki canlı web konteynerinin bugünkü durumu değildir. Önceki Aşama 15 raporunun 2026-12-11 eki `/health/db` için HTTP 200 kaydetmişti; güncel koşu bu sonucu tekrarlayamadı.

## 7. Regresyon testleri

Bugünkü komutlar ve sonuçlar:

| Komut/kontrol | Sonuç |
|---|---|
| `.venv\Scripts\python.exe -m unittest discover -s tests -v` | **117 test: 103 geçti, 14 atlandı, 0 başarısız** (`Ran 117 tests in 2.847s`, `OK (skipped=14)`). |
| `docker compose config --quiet` | **PASS** |
| `docker compose -f compose.a07-test.yaml config --quiet` | **PASS** |
| `git diff --check` (önceki denetimde; bu ekte uygulama kaynaklarında değişiklik yok) | **PASS**, satır sonu uyarıları mevcut. |

## 8. Atlanan 14 canlı SQL testi

Bugünkü unittest çıktısındaki atlama nedenleri test kodundaki opt-in koşullarıdır. Bunlar **başarılı sayılmamıştır**:

| Grup | Atlanan test sayısı | Kodda görülen ön koşul |
|---|---:|---|
| A07 | 9 | `SOCIETAS_RUN_SQLSERVER_TESTS=1` ve canlı SQL test ortamı. |
| A06 finans | 1 | `SOCIETAS_RUN_SQLSERVER_TESTS=1` ve A06 SQL fixture’ları. |
| A09 kurumsal hafıza | 1 | `SOCIETAS_RUN_A09_SQLSERVER_TESTS=1`, uygulama ve fixture DB bağlantıları; opsiyonel web endpoint/konteyner erişimi. |
| A10 audit | 2 | `SOCIETAS_RUN_A10_SQLSERVER_TESTS=1`, signing key ve fixture/app SQL bağlantıları. |
| A11 reporting | 1 | `SOCIETAS_RUN_A11_SQLSERVER_TESTS=1`, açıkça `Societas_A11_Test` hedefli bağlantı ve audit signing secret. |
| **Toplam** | **14** | Gerekli canlı servis ve bağlantılar bu oturumda erişilebilir değildi. |

A07 suite’i önceki 11 Aralık raporunda izole `a07-db` örneğinde 9/9 geçmiş olarak kaydedilmiştir. A06/A09/A10/A11 testlerinin önceki standart koşuda skip edildiği raporda belirtilmiştir. Bugünkü standart koşuda hiçbir canlı test grubu ayrıca çalıştırılmadı.

## 9. SQL Server Error 17836 incelemesi

**Durum: İncelendi — kök neden henüz belirlenemedi.**

- 12 Aralık 2026 yaklaşık 10:59 ve 11:43 saatlerine, `172.18.0.1` istemci adresine ve verilen 17836 mesajına ilişkin ayrıntılar bu görevde kullanıcı tarafından sağlandı.
- `rg` ile depo raporları ve log dosyalarında `17836` araması yapıldı; mevcut proje dosyalarında ham olay/log satırı bulunmadı. Önceki Aşama 15 raporu logların incelendiğini genel olarak yazıyor, ancak bu 17836 olayının zaman damgalı DB satırlarını veya aynı zaman aralığındaki web istekleriyle korelasyon tablosunu içermiyor.
- Bugün Docker Engine erişilemediğinden `docker compose logs` ile aynı aralıkta web/DB logları alınamadı; bağlantı kuran süreç/istemci de belirlenemedi.
- `172.18.0.1` adresi tek başına özgül istemciyi veya hatalı isteğin kaynağını tanımlamaz. Verilen `/`, `/login`, `/dashboard`, CSS ve health istekleri aynı zaman aralığında olsa bile bunlar SQL 17836 istemcisini kanıtlamaz.
- Bu hata bu kanıtlarla çözülmüş, zararsız veya veri bozulmasının göstergesi ilan edilmiyor. Etkisi: istemci/protokol kaynağı ve tekrarlama durumu belirsiz açık operasyonel risk. Resmî Faz 1 ölçütü bilinmediğinden tek başına kabulü engelleyip engellemediği belirlenemiyor; SQL erişilebilirliği ve gerekli resmi kabul kanıtı zaten bu oturumda doğrulanamadı.

## 10. `DeleteDbName`, veritabanı durumu ve `AUTO_CLOSE`

- Önceki Aşama 15 raporunun 2026-12-11 eki `Societas` ile `Societas_A11_Test` veritabanlarının `ONLINE`, `AUTO_CLOSE=ON` olduğunu ve oluşturulma tarihlerini koruduğunu kaydetmiştir. Bunlar tarihsel SQL katalog gözlemleridir.
- Bugün SQL bağlantısı kurulamadığı için bu iki veritabanının mevcut adları, durumları ve `is_auto_close_on` değerleri yeniden sorgulanmadı; güncel durum **BLOCKED**.
- Önceki raporda `DeleteDbName` mesajlarının `AUTO_CLOSE=ON` ile ilişkili geçici katalog kapanışı olduğu açıklanmış. Ham SQL Server log satırları, olay korelasyonu veya bugün yeniden üretilmiş kanıt bu çalışma alanında yoktur. Bu nedenle açıklama makul bir önceki rapor hipotezidir; bu ekte kesin neden olarak benimsenmemiştir.
- `AUTO_CLOSE` değeri bu görevde değiştirilmedi. Bu oturumda DB/volume silme, sıfırlama veya ana DB üzerinde yazma yapan komut çalıştırılmadı.

## 11. Yapılan değişiklikler

- Yalnız bu denetim eki mevcut `reports/SOCIETAS_ASAMA_1_DOGRULAMA_KAYDI.md` dosyasına eklendi; önceki kayıt korundu.
- Uygulama, Compose, test veya veritabanı dosyalarında değişiklik yapılmadı. Güvenle ve kanıtla gerekçelendirilebilecek kod düzeltmesi tespit edilmedi.

## 12. Yeniden çalıştırılan doğrulamalar

- Bugünkü unit test paketi: 117 / 103 geçti / 14 skip / 0 fail.
- Compose ana ve A07 yapılandırma kontrolleri: ikisi de geçti.
- Geçici yerel Flask örneği: `/login` 200; `/health/db` 503.
- Docker durum/log sorguları: named pipe `permission denied`.
- SQL TCP port kontrolleri: 14335 ve 14336 zaman aşımı; canlı SQL sorgusu çalıştırılamadı.
- İstenen resmi kaynak dosyaları çalışma ağacında bulunamadı.

## 13. Açık sorunlar ve riskler

1. Resmî Faz 1 gereksinimleri/planı yok; resmi kapsam ve kabul maddeleri eşleştirilemiyor.
2. Docker Engine ve SQL portlarına bugün erişilemedi; bugünkü SQL, DB durumu ve TLS kanıtı yok.
3. `/health/db` bugünkü yerel koşuda 503 verdi.
4. 14 canlı SQL testi standart koşuda atlandı; bugünkü koşuda canlı olarak yeniden çalıştırılmadı.
5. Error 17836 için olayla eşleşen ham log ve istemci atfı yok; kök neden bilinmiyor.
6. `AUTO_CLOSE` ve `DeleteDbName` için yalnız tarihsel rapor kanıtı var; bugünkü durum ve nedensellik doğrulanamadı.

## 14. Faz 1 kabul kararı

**FAZ 1: DOĞRULAMA BEKLİYOR.** Resmî Faz 1 planı bulunmadığından hangi ölçütlerin zorunlu olduğu belirlenemiyor. Ayrıca bugünkü SQL bağlantısı ve `/health/db` canlı doğrulaması başarısız/erişilemez; geçmiş tarihli başarılar bugünkü kanıt yerine kullanılamaz. Error 17836 açık araştırma riski olarak kalıyor; resmi gereksinimle bağlantısı bilinmiyor.

## 15. Faz 2'ye geçiş için kalan koşullar

Faz 2'ye geçilmedi. Önce resmî plan ve gereksinim dosyaları sağlanmalı; Docker/SQL erişimiyle uygulamanın gerçek hedefinde `SELECT 1`, DB adı/durumu ve TLS sertifika doğrulaması yeniden alınmalı; `/health/db` 200 doğrulanmalı; canlı testler yalnızca açıkça izole edilmiş doğru test DB’lerinde çalıştırılmalı. Error 17836 için aynı zaman damgalarında ham web/SQL log korelasyonu ve bağlantı kuran istemci araştırılmalı. `AUTO_CLOSE` kapalı veya açık varsayılmadan, mevcut ayar salt okunur sorguyla doğrulanmalı.

**Veri güvenliği:** Bu çalışma oturumunda `down -v`, volume silme, `DROP`, `TRUNCATE`, toplu silme, migration veya ana DB’ye yazan işlem çalıştırılmadı. `.env` sırları rapora veya çıktıya alınmadı.
