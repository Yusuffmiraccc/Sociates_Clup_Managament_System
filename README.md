# Societas Club Management System

Kulüp yönetimi, etkinlik katılımı, bütçe/finans, kulüpler arası iş birliği ve kurumsal hafıza (devir-teslim) içeren bir Flask + SQL Server web uygulamasıdır.

## Teknoloji Yığını

- **Backend:** Python 3.13 (proje hedefi), Flask, gunicorn. Python 3.14 mevcut venv'de birim testleri çalışır; canlı ODBC/SQL Server matrisiyle doğrulanmamıştır.
- **Veritabanı:** SQL Server 2016 SP1 veya üstü sözdizimi hedefi (`CREATE OR ALTER` kullanımı); Docker imajı SQL Server 2025 Express, `pyodbc` ve ODBC Driver 18.
- **Container:** Docker Compose (mcr.microsoft.com/mssql/server:2025-latest + Flask web servisi)
- **Frontend:** HTML (Jinja2), Vanilla JavaScript
- **Güvenlik:** Session kimlik doğrulama, CSRF (`X-CSRF-Token`), signed HTTP-only SameSite=Lax çerezler, least-privilege SQL rolü (`SocietasAppRole`), Werkzeug scrypt şifre hashleme
- **Audit:** Signed SQL session context, audit vocabulary, reddedilen istek kaydı

## Klasör Yapısı

```
/app                 # Flask uygulaması (routes, repositories, static, templates)
/database            # Migration (schema/), güvenlik (security/) ve SQL testleri (tests/)
/docs                # Aşama kullanım kılavuzları ve raporları (Markdown)
/scripts             # İşletim komut dosyaları (run_app.ps1, create_coordinator.py vb.)
/tests               # Python unittest suite'i
```

## Ortam Değişkenleri (`.env`)

Kök dizinde `.env.example` dosyasını `.env` olarak kopyalayın ve güçlü değerler girin. `.env` **asla repoya commit edilmemelidir**.

| Değişken | Açıklama |
|----------|----------|
| `MSSQL_SA_PASSWORD` | SQL Server `sa` şifresi |
| `DB_USER` | Uygulama veritabanı kullanıcısı (ör. `SocietasAppLogin`) |
| `DB_PASSWORD` | Uygulama veritabanı şifresi |
| `DB_NAME` | Veritabanı adı (ör. `Sociates_Import`) |
| `DB_HOST_PORT` | Ana makine üzerinden SQL portu (ör. `14335`) |
| `SOCIETAS_SECRET_KEY` | Flask secret key (en az 32 bayt) |
| `SOCIETAS_DB_CONNECTION` | ODBC bağlantı dizesi (Docker/web içinde kullanılır) |
| `SOCIETAS_COOKIE_SECURE` | Çerez güvenli bayrağı (`0` veya `1`) |
| `SOCIETAS_DOCUMENT_STORAGE_PATH` | Belge depolama yolu |

### SQL migration sırası

Temiz veritabanında `setup_database.ps1` şu sırayı uygular: `create_database.sql`, `schema/01_create_user_tables.sql`, `seed/01_insert_roles.sql`, `seed/02_create_club_tables.sql`, `schema/03_core_management.sql`, `schema/05_create_event_participants.sql`, `schema/06_budget_finance.sql`, `schema/07_personal_rules_k5_k10.sql`, `schema/08_collaborations.sql`, `schema/09_corporate_memory.sql`, `schema/10_audit_logs.sql`, `schema/11_reporting.sql`, ardından `security/03_core_management_app_permissions.sql`, `security/06_finance_app_permissions.sql`, `security/08_collaboration_app_permissions.sql`, `security/09_corporate_memory_app_permissions.sql`, `security/10_audit_logs_app_permissions.sql` ve `security/11_reporting_app_permissions.sql`. `SocietasAppRole`, schema/10 öncesinde oluşturulur.

## Kurulum ve Çalıştırma

### Yeni ve boş veritabanı ile

Windows LocalDB veya Windows Integrated Authentication erişimi olan SQL Server için temiz kurulum komutu:

```powershell
.\scripts\setup_database.ps1 -ServerInstance '(localdb)\MSSQLLocalDB'
```

Kurulum yalnızca `Societas` veritabanı henüz yoksa çalışır; var olan veritabanı varsa durur ve hiçbir migration çalıştırmaz. Betik sırayla Users/Roles, Clubs/Memberships, A01–A04 core şeması, A05–A09 migration'ları ve login'in mevcut A10 audit startup bağımlılığını uygular. Hata sonrası veritabanını otomatik silmez veya sıfırlamaz; kısmi kurulum disposable instance üzerinde elle incelenmelidir. `.bak/.mdf/.ldf` dosyalarını restore etmez veya değiştirmez.

SQL Server Docker/container için bu PowerShell betiği integrated auth beklediğinden kullanılmaz. Boş bir SQL Server instance/container ve SQLCMD ile aynı migration dosyalarını README'de listelenen sırayla yönetici hesabıyla uygulayın; parola değerlerini komut satırına yazmayın. Mevcut Societas named volume'ünü temiz kurulum amacıyla silmeyin.

İlk coordinator hesabı için, yeni DB'ye yetkili admin bağlantısını `SOCIETAS_ADMIN_DB_CONNECTION` ortamına güvenli biçimde tanımlayın ve çalıştırın:

```powershell
.\.venv\Scripts\python.exe .\create_coordinator.py
```

Script yeni bir kullanıcı ekler; aynı e-posta zaten varsa durur ve hiçbir mevcut hesabı değiştirmez. `database/security/provision_local_app_login.ps1` yalnızca LocalDB geliştirme kurulumu içindir; mevcut SocietasAppLogin veya DPAPI credential varsa parola/credential'ı değiştirmeyi reddeder. Sunucu deployment'ında DBA ayrı bir app login ve ilgili `database/security/*_app_permissions.sql` izinlerini oluşturmalıdır.

Flask login ve DB session context'i bu repository'deki mevcut A10 audit tablolarına/prosedürlerine de bağlıdır. Clean setup bunların yalnızca mevcut runtime bağımlılığını kurar; A10 feature davranışı bu A00–A09 kurulum talimatının kapsamı değildir. Kurulumdan sonra A10 signing key'i `scripts/provision_audit_signing_key.py` ile güvenli `.env`/ortam ayarları üzerinden provision edin.

### Docker Compose ile

1. Docker Desktop'ı kurup Linux container'ları etkinleştirin.
2. `.env.example` dosyasını `.env` olarak kopyalayın ve güçlü değerler girin.
3. `docker compose config` ile yapılandırmayı doğrulayın.
4. `docker compose up -d db` ile SQL Server konteynerini başlatın ve sağlıklı (`healthy`) olmasını bekleyin.
5. Boş instance/container için schema SQL dosyalarını yukarıdaki kurulum sırasıyla yöneticinin SQLCMD oturumundan uygulayın. README mevcut bir backup restore etmeyi zorunlu kılmaz.
6. Ayrı app principal ve minimum izinleri DBA ile oluşturun; A10 audit anahtarını provision edin.
7. Başlangıç coordinator hesabı, en az bir kulüp üyeliği ve event type tanımlayın.
8. `docker compose up -d --build` ile web'i başlatın.
9. Uygulama: `http://127.0.0.1:<WEB_HOST_PORT>/login` (varsayılan 8080 → container içinde 5057)

### Lokal Python ile

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
$env:SOCIETAS_SECRET_KEY="..."
$env:SOCIETAS_DB_CONNECTION="DRIVER={ODBC Driver 18 for SQL Server};..."
.\.venv\Scripts\python.exe -m flask --app app:create_app run --host 127.0.0.1 --port 5057
```

## Test Komutları

```powershell
.\.venv\Scripts\python.exe -m pytest -p no:cacheprovider .\tests -q -rs
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
.\.venv\Scripts\python.exe -m compileall -q app tests
node --check app/static/js/collaborations.js
node --check app/static/js/corporate_memory.js
node --check app/static/js/finance.js
node --check app/static/js/participants.js
node --check app/static/js/definitions.js
node --check app/static/js/events.js
node --check app/static/js/allocations.js
# Live SQL test suites write fixtures; follow docs/ASAMA_09_KULLANIM.md for isolated setup. Do not point them at Sociates_Import.
```

## Aşama Durumu Özeti

| Aşama | İçerik | Durum |
|-------|--------|-------|
| A00 | Yeni DB kurulum, başlangıç coordinator ve app principal güvenliği | ✅ Kod ve dokümantasyon hazır; SQL Server'da canlı kurulum bekliyor |
| A01 | Temel tanımlar ve çekirdek şema | ✅ Migration mevcut; canlı SQL doğrulaması bekliyor |
| A02 | Kulüp ve üyelik yönetimi | ✅ API, ekran ve prosedürler eklendi; canlı SQL doğrulaması bekliyor |
| A03 | Etkinlik türü, başvuru, inceleme ve iptal | ✅ API, ekran ve prosedürler eklendi; canlı SQL doğrulaması bekliyor |
| A04 | Salon ve ekipman tahsisi | ✅ API, ekran ve prosedürler eklendi; canlı SQL doğrulaması bekliyor |
| A05 | Etkinlik katılımcıları | ✅ Tamamlandı |
| A06 | Bütçe, gider talebi, onay, ödeme, idempotency | ✅ Kabul Edildi |
| A07 | K5–K10 kişisel iş kuralları | ✅ Tamamlandı |
| A08 | Kulüpler arası iş birliği, davet, görev yönetimi | ✅ Tamamlandı |
| A09 | Kurumsal hafıza, belge/karar/görev/devir teslim | ✅ İzole canlı test 1/1 geçti; tarayıcı kabul senaryosu ayrıca bekliyor |
| A11 | Salon, kulüp/etkinlik, bütçe/gider ve ekipman rapor SQL katmanı | ✅ İzole canlı test 1/1 geçti; tarayıcı kabul senaryosu ayrıca bekliyor |

### Açık İşler (BLOCKED / Eksik)

- **SQL Server 2016** doğrulaması: hedef runtime mevcut değil; tüm doğrulamalar SQL Server 2025 / compatibility 170 üzerinden yapıldı.
- **Mevcut kullanıcı hash/parola sıfırlaması:** bazı kullanıcı hashleri Werkzeug formatında değil; login reddedebilir.
- **A09 tarayıcı E2E:** izole canlı SQL testi 1/1 geçti; gerçek kullanıcı tarayıcı akışı bu denetimde çalıştırılmadı.
- **A11 tarayıcı E2E:** izole canlı raporlama SQL testi 1/1 geçti; gerçek kullanıcı tarayıcı akışı bu denetimde çalıştırılmadı.
- **Tarayıcı GUI E2E testleri:** A08 ve A09 için gerçek tarayıcı otomasyonu henüz çalıştırılmadı.
- **A00–A04:** `scripts/setup_database.ps1` yeni DB için Windows integrated-auth migration zinciri sağlar; SQL Server 2016 SP1 ve Docker SQL authentication üzerinde canlı kurulum henüz doğrulanmadı.
- **A01–A04 canlı kabulü:** iş akışları için birim/API testleri mevcut; prosedür oluşturma, yetki sınırları ve tahsis eşzamanlılığı SQL Server üzerinde henüz çalıştırılmadı.
- **A08 canlı kabulü:** uygulama/SQL bileşenleri mevcut; bu güncel denetimde ayrı A08 canlı SQL kabul grubu çalıştırılmadı.
- **My Club canlı E2E:** route ve role policy testleri geçti; tarayıcı üzerinden izole SQL senaryosu henüz çalıştırılmadı.

Güncel denetim kanıtı ve Aşama 1 kararı için `reports/SOCIETAS_ASAMA_1_DOGRULAMA_KAYDI.md` ve `docs/SOCIETAS_ASAMA_1_TEKNIK_RAPOR.docx` dosyalarına bakın. Aşama 1 bu denetimde açık bırakılmıştır.

## Güvenlik Notları

- `SocietasAppRole` yalnızca gereken stored procedure'leri `EXECUTE` eder; tabloya doğrudan `SELECT`/`INSERT`/`UPDATE`/`DELETE` izni yok.
- Tüm SQL çağrıları pyodbc parametre bağlamasıyla yapılır (SQL injection koruması).
- Mutasyon istekleri CSRF token korumasından geçer.
- Yüklenen belgeler (PDF/DOCX) imza/yapı kontrolünden geçirilir ve `societas-documents` adlı Docker volume dışında depolanır; public URL yok.

## Git İş Akışı

```powershell
git status
git add <dosyalar>
git commit -m "Açıklayıcı commit mesajı"
```

Büyük veritabanı yedek dosyaları (`.mdf`, `.ldf`, `.bak`) `.gitignore` kapsamında izlenmez.
