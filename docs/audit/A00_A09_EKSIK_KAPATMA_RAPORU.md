# SOCIETAS A00–A09 Eksik Kapatma Raporu

Tarih: 2026-12-05  
Kapsam: Önceki `A00_A09_TEKNIK_EKSIK_ANALIZI.md` içindeki bulguların kod ve dokümantasyonla kapatılması. Bu rapor canlı SQL kabulü iddiası taşımaz.

## Sonuç

A00 kurulum yönergesi ile A01–A04 eksik çekirdek akışları kodlandı. A05 roster listeleme yetkisi oturum kullanıcısına bağlandı. A06–A09 mevcut prosedür/API özellikleri korunarak yeni setup zincirine alındı. Kod seviyesindeki API ve birim kontrolleri geçti. SQL Server erişimi olmadığı için migration uygulaması, SQL kabul testleri, işlem eşzamanlılığı ve yetki sınırları canlı veritabanında doğrulanmadı.

## Bulgu ve uygulama durumu

| Bulgu | Uygulama | Durum |
|---|---|---|
| A00 temiz kurulum zinciri | `scripts/setup_database.ps1` yeni DB dışında çalışmaz; sıralı migration uygular, hata sonrası drop/reset yapmaz. README'de LocalDB/SQL Server ve Docker notları eklendi. | Kodlandı; canlı kurulum bekliyor |
| A00 kullanıcı ve app principal | `create_coordinator.py` admin bağlantısı ve etkileşimli parola ister; mevcut e-postayı değiştirmez. LocalDB provision betiği mevcut login/credential üstüne yazmayı reddeder. | Kodlandı; SQL provisioning bekliyor |
| A00 veri dosyası koruması | `.gitignore` backup/data dosyalarını ignore eder; bu görevde MDF/LDF/backup dosyaları açılmadı, taşınmadı veya silinmedi. | Korundu |
| A01 çekirdek tablolar | `database/schema/03_core_management.sql`: event type, event, hall, equipment ve tahsis tabloları; tekrar çalıştırılabilir guardlar ve beklenen kolon kontrolleri. | Kodlandı; migration test edilmedi |
| A02 kulüp/üyelik | Kulüp CRUD, üyelik görünümü/güncellemesi, temsilci rol senkronizasyonu; Flask API, tanımlar ekranı. Temsilci ataması koordinatör ile sınırlı. | Kodlandı; canlı SQL kabulü bekliyor |
| A03 etkinlik lifecycle | Taslak oluşturma/güncelleme, gönderme, koordinatör incelemesi, iptal; ekran ve API. | Kodlandı; canlı SQL kabulü bekliyor |
| A04 salon/ekipman | Kapasite/stok kontrolleri, çakışma kontrolü, tahsis ve iptal akışları; ekran ve API. | Kodlandı; eşzamanlılık SQL testleri bekliyor |
| A05 katılımcı listeleme | Repository ve prosedür actor ID alıyor; yalnızca aktif kullanıcı ve ilgili kulüp üyesi/koordinatör erişebiliyor. | Kodlandı; mevcut testler geçti, SQL test bekliyor |
| A06 finans | Var olan schema ve izin migration'ları yeni kurulum sırasına dahil edildi. | Kod değişikliği yok; canlı DB kabulü bekliyor |
| A07 K5–K10 | Mevcut kural migration'ı kurulum zincirine dahil edildi. Resmi gereksinim metni doğrulanamadığından ikincil kaynak eşlemesi kesin gereksinim kabul edilmedi. | Kaynak ve canlı SQL doğrulaması bekliyor |
| A08 iş birliği | Var olan migration/izin zinciri kurulum akışına dahil edildi. | Canlı SQL kabulü bekliyor |
| A09 kurumsal hafıza | Var olan migration/izin zinciri kurulum akışına dahil edildi. | Canlı SQL ve tarayıcı kabulü bekliyor |

## Başlıca değişiklik noktaları

- Yeni A01–A04 SQL: `database/schema/03_core_management.sql`, `database/security/03_core_management_app_permissions.sql`.
- API/repository: `app/routes/core_management.py`, `app/repositories/core_management.py`; Flask kayıtları `app/__init__.py` içinde.
- Sayfalar ve istemci kodu: `app/templates/{definitions,events,allocations}.html`, `app/static/js/{definitions,events,allocations}.js`.
- Kurulum/hesap güvenliği: `scripts/setup_database.ps1`, `create_coordinator.py`, `database/security/provision_local_app_login.ps1`.
- A05 actor kısıtı: `database/schema/05_create_event_participants.sql`, `app/repositories/participants.py`, `app/routes/participants.py`.

## Kalan kabul koşulları

1. İmha/restore işlemi yapmadan disposable, boş SQL Server instance'ında setup zincirini çalıştırıp bütün batch'lerin başarılı olduğunu görmek.
2. A01–A04 prosedürlerini en az iki kimlikle sınamak: coordinator ve yetkisiz/başka kulüp kullanıcısı.
3. Çakışan salon ve stok yarışlarını eşzamanlı SQL oturumlarıyla doğrulamak; rollback ve iptal sonrası kaynak serbest kalmasını ölçmek.
4. A05–A09 ve A10 startup bağımlılığı için canlı SQL testlerini tekrar çalıştırmak.
5. Resmi PDF/plan/ödev gereksinim metnini temin edip K5–K10 ile kalan kabul maddelerini kaynak bazında teyit etmek.

Önceki denetimde kaydedilmiş view/function minimumları ve örnek veri eşikleri bu değişiklik setinde kapatılmadı. Resmi şartname bulunmadığından ilgili asgari adetleri ve örnek veri miktarlarını doğrulayacak kaynak yok; A00–A04 domain akışları bu gereksinimleri kendiliğinden karşılamış sayılmaz.

SQL Server bu çalışma ortamında erişilebilir olmadığı için bu rapor maddeleri “kodlandı” ile “canlı kabul edildi” durumlarını ayrı tutar.

## Komutlar ve ortam

- `git status --short`, SQL/schema/test dosya envanteri, migration çağrı sırası ve setup betiği incelendi; kullanıcı değişiklikleri korunuyor.
- `SqlLocalDB.exe info`: LocalDB registry erişim hatası.
- `sqlcmd -S '(localdb)\MSSQLLocalDB' -E -b -l 5 -Q "SET NOCOUNT ON; SELECT @@SERVERNAME, DB_NAME();"`: exit 1, login timeout / server bulunamadı.
- `docker ps --format '{{.Names}} {{.Status}}'`: Docker daemon named pipe erişimi reddedildi.
- `Get-Service` SQL/Docker filtrelemesi: Service Control Manager erişimi reddedildi.
- Workspace'te resmi PDF/DOCX/TXT dosyaları aranıp bulunamadı.
- `\.venv\Scripts\python.exe -m unittest discover -s tests`: 76 toplam, 63 PASS, 13 SKIP, 0 test FAIL.
- Compile, tüm JS `node --check`, setup PowerShell parser ve `git diff --check`: PASS.

Bağlantı testleri yalnızca instance erişimini sorguladı; migration, DB fixture, secret, MDF/LDF, backup veya `.env` okunmadı. Test için disposable olduğu doğrulanmış bir hedef yoktu.

## Kabul durum sınıfları

- **PASS:** 63 yerel test ve sözdizimi/derleme/whitespace kontrolleri.
- **SKIP:** 13 canlı SQL testinin ortam değişkeni ve fixture nedeniyle otomatik atlanması; başarı sayılmaz.
- **BLOCKED:** A00–A10 canlı SQL migration, metadata, izin, işlem, concurrency ve API/DB kabul kontrolleri.
- **FAIL:** Yerel test başarısızlığı yok; SQL bağlantı hatası uygulama kabul testi başarısızlığı değildir.
- **NOT IMPLEMENTED / açık:** A01–A04 gerçek SQL acceptance fixture paketi bu turda eklenmedi; view/function örnek sayısı, seed eşikleri ve resmi K5–K10 izlenebilirliği kaynak yokluğundan tamamlanmadı.

## Migration ve izin sonuçları

Setup'ta bulunan sıralı 17 adım `A00_A09_LIVE_SQL_ACCEPTANCE.md` tablosunda tek tek listelendi. `create_database.sql` ile başlayan hiçbir DDL veya grant çalıştırılmadı. Her migration için canlı sonuç BLOCKED; tablolar/kısıtlar/indeksler/prosedürler/view/function/trigger/izin metadata'sı sorgulanmadı. Setup'ın var olan DB'yi reddetmesi ve auto-drop/reset içermemesi kaynak koddan incelendi; hata anında DB davranışı SQL üzerinde test edilmedi.

## Yetki ve concurrency sonuçları

A02 temsilci rolü, A03 event lifecycle, A04 salon/stok yarışları ve A05 participant izolasyonu yalnızca birim/API veya kaynak inceleme seviyesinde kaldı. Canlı SQL kimlikleriyle coordinator/representative/outsider karşılaştırması, cross-club reddi, rollback, iptal sonrası kaynak serbest kalması ve iki oturumlu race testi yapılmadı; tümü BLOCKED.

## Resmî şartname ve açık riskler

Üç resmi kaynak adı workspace aramasında bulunmadı; gereksinim maddesi, sayfa/bölüm numarası veya minimum adet uydurulmadı. View/function minimumları, örnek veri eşikleri ve K5–K10 resmi eşlemesi BLOCKED. SQL Server 2016 SP1 uyumluluğu da uyumlu runtime bulunmadığından doğrulanmadı. Ortam/sonuç ayrıntısı `A00_A09_LIVE_SQL_ACCEPTANCE.md` ve `A00_A09_TEST_SONUCLARI.md` raporlarında kayıtlıdır.
