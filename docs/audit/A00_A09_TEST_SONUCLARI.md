# SOCIETAS A00–A09 Test Sonuçları

Tarih: 2026-12-05 (Europe/Istanbul)  
Komutlar mevcut `.venv` ve çalışma alanında yürütüldü. Canlı bağlantı teşhisinin ayrıntısı `A00_A09_LIVE_SQL_ACCEPTANCE.md` içindedir.

## Çalıştırılan kontroller

| Kontrol | Sonuç |
|---|---|
| `\.venv\Scripts\python.exe -m unittest discover -s tests` | 76 test bulundu; 63 geçti, 13 canlı SQL testi ortam değişkeni/fixture gerektirdiği için skip edildi; başarısız test yok. |
| `\.venv\Scripts\python.exe -m compileall -q app tests create_coordinator.py` | Başarılı. |
| `node --check` tüm `app/static/js/*.js` dosyalarında | Başarılı. |
| PowerShell Parser ile `scripts/setup_database.ps1` | Sözdizimi hatası yok. Script çalıştırılmadı; yalnızca parse edildi. |
| `git diff --check` | Başarılı; yalnızca Git'in LF/CRLF dönüşüm uyarıları var. |

Yeni A01–A04 API için 8 birim testi eklendi: `test_new_pages_require_login_and_render_for_authenticated_users`, `test_api_requires_authenticated_session`, `test_club_create_uses_session_actor`, `test_mutations_require_csrf`, `test_event_date_range_validated_before_database`, `test_event_creation_passes_actor_and_validated_values`, `test_invalid_equipment_stock_rejected_before_database`, `test_database_authorization_errors_are_sanitized`. Bunlar gerçek SQL Server kabul testi değildir.

## Canlı testlerin durumu

13 skip: 9 A07 SQL kural testi, 1 A06 finance SQL testi, 1 A09 live acceptance testi ve 2 A10 audit SQL testi. A05 SQL scripti ayrı olduğundan skip sayısına dahil değildir; o da çalıştırılmadı. SQL Server/LocalDB bu oturumda kullanılamadı. LocalDB kontrolü Windows registry erişim hatası verdi; `sqlcmd` salt-okunur bağlantı probe'u login timeout / server not found verdi; Docker daemon named pipe erişimi reddedildi; Service Control Manager okunamadı. Bu nedenle aşağıdakiler doğrulanmamıştır:

- `database/schema/03_core_management.sql` ve tam setup migration zincirinin SQL Server tarafından derlenmesi/uygulanması.
- Gerçek kullanıcı/rol/izin tablosuyla A01–A05 yetki testleri.
- Salon çakışması ve ekipman stok tahsisinin eşzamanlı oturum davranışı.
- Finans, iş birliği, kurumsal hafıza ve audit prosedürlerinin canlı regression testi.
- SQL Server 2016 SP1 uyumluluğu ve Docker SQL authentication kurulumu.

Bu nedenle sonuç “kod ve yerel testler geçti; canlı SQL kabulü bekliyor” şeklindedir. İlk denemede varsayılan `python` WindowsApps alias'ı çalıştırılamadı; test ve compile kontrolleri repo içindeki `.venv` yorumlayıcısıyla tekrar edilerek başarıyla tamamlandı. Root düzeyindeki `unittest discover` 0 test bulduğu için doğru `-s tests` seçeneği kullanıldı. Resmi gereksinim dosyaları workspace aramasında bulunamadı. Hiçbir aşama PASS işaretlenmedi.

## Durum ayrımı ve kabul kapsamı

- **PASS:** 63 yerel/birim test; Python compile, JavaScript syntax, PowerShell parse ve önceki `git diff --check` kontrolü.
- **SKIP:** 13 SQL Server bağımlı Python test. Başarı sayısına dahil değildir.
- **BLOCKED:** Migration uygulama/metadata/permissions, A02–A05 canlı DB yetkisi, A04 eşzamanlılık/rollback, A06–A10 canlı regression, SQL Server 2016 matrisi ve resmi şartname eşlemesi.
- **FAIL:** Bu çalıştırmada başarısız test yok. SQL bağlantı girişimi environment bağlantı hatasıyla sonuçlandı; bu, uygulama testi FAIL sonucu değildir.
- **NOT IMPLEMENTED / açık kabul:** Bu çalışma kapsamında A01–A04 için ayrı gerçek SQL fixture/live acceptance testi eklenmedi; SQL nesne minimumları ve örnek veri eşikleri resmi kaynak olmadığı için kapatılmadı.
