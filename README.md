# Societas Club Management System

Kulüp yönetimi, etkinlik katılımı, bütçe/finans, kulüpler arası iş birliği ve kurumsal hafıza (devir-teslim) içeren bir Flask + SQL Server web uygulamasıdır.

## Teknoloji Yığını

- **Backend:** Python 3.13, Flask, gunicorn
- **Veritabanı:** SQL Server 2025 Express (LocalDB / Docker), `pyodbc`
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
| `DB_NAME` | Veritabanı adı (ör. `Societas`) |
| `DB_HOST_PORT` | Ana makine üzerinden SQL portu (ör. `14335`) |
| `SOCIETAS_SECRET_KEY` | Flask secret key (en az 32 bayt) |
| `SOCIETAS_DB_CONNECTION` | ODBC bağlantı dizesi (Docker/web içinde kullanılır) |
| `SOCIETAS_COOKIE_SECURE` | Çerez güvenli bayrağı (`0` veya `1`) |
| `SOCIETAS_DOCUMENT_STORAGE_path` | Belge depolama yolu |

## Kurulum ve Çalıştırma

### Docker Compose ile

1. Docker Desktop'ı kurup Linux container'ları etkinleştirin.
2. `.env.example` dosyasını `.env` olarak kopyalayın ve güçlü değerler girin.
3. `docker compose config` ile yapılandırmayı doğrulayın.
4. `docker compose up -d db` ile SQL Server konteynerini başlatın ve sağlıklı (`healthy`) olmasını bekleyin.
5. SQL Server yedeğini geri yükleyin (`RESTORE FILELISTONLY` + `RESTORE DATABASE ... WITH MOVE`).
6. Uygulama rolünü ve izinleri oluşturun (`database/security/` altındaki betikler).
7. `docker compose up -d --build` ile tüm servisleri başlatın.
8. Uygulama: `http://127.0.0.1:<WEB_HOST_PORT>/login` (varsayılan 8080 → container içinde 5057)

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
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
.\.venv\Scripts\python.exe -m compileall -q app tests
node --check app/static/js/collaborations.js
node --check app/static/js/corporate_memory.js
node --check app/static/js/finance.js
node --check app/static/js/participants.js
$env:SOCIETAS_RUN_SQLSERVER_TESTS = '1'
.\.venv\Scripts\python.exe -m unittest discover -s tests -p test_asama07_live_sqlserver.py -v
```

## Aşama Durumu Özeti

| Aşama | İçerik | Durum |
|-------|--------|-------|
| A05 | Etkinlik katılımcıları | ✅ Tamamlandı |
| A06 | Bütçe, gider talebi, onay, ödeme, idempotency | ✅ Kabul Edildi |
| A07 | K5–K10 kişisel iş kuralları | ✅ Tamamlandı |
| A08 | Kulüpler arası iş birliği, davet, görev yönetimi | ✅ Tamamlandı |
| A09 | Kurumsal hafıza, belge/karar/görev/devir teslim | ⚠️ Kısmen Tamamlandı (canlı testler tekrar edilmeli) |

### Açık İşler (BLOCKED / Eksik)

- **SQL Server 2016** doğrulaması: hedef runtime mevcut değil; tüm doğrulamalar SQL Server 2025 / compatibility 170 üzerinden yapıldı.
- **Mevcut kullanıcı hash/parola sıfırlaması:** bazı kullanıcı hashleri Werkzeug formatında değil; login reddedebilir.
- **A09 canlı testleri:** Docker Desktop / SQL Server ve Flask web servisi başlatılarak `SOCIETAS_RUN_SQLSERVER_TESTS=1` ile tekrar çalıştırılmalı.
- **Tarayıcı GUI E2E testleri:** A08 ve A09 için gerçek tarayıcı otomasyonu henüz çalıştırılmadı.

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