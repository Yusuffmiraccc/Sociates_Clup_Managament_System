# Societas — Aşama 06: Bütçe ve Finans

> **Son kapanış: 2026-11-27.** Önceki 2026-11-25 kabul turunda tarayıcı ve ayrı DB hesabı eksikti. Bu eksikler gerçek Chrome E2E ve `SocietasAppLogin` ile doğrulandı; form reset ve ODBC Türkçe hata metni sorunları giderildi. A06 finans kabulü tamamlandı. Tek etkin mevcut hesabın desteklenmeyen parola hash'i ve SQL Server 2016 çalışma zamanı doğrulaması açık sınırdır; Aşama 08 kararı bu nedenle **koşulludur**. Ayrıntılar bu belgenin sonundaki “A06 final kapanış” bölümündedir.

## İnceleme ve kararlar

Canlı `(localdb)\MSSQLLocalDB` / `Societas` veritabanında `dbo.Clubs`, `dbo.Events`, `dbo.Users`, `dbo.Roles` ve `dbo.UserRoles` doğrulandı. Finans tabloları/nesneleri önceden yoktu; depodaki SQL klasörlerinde de finans uygulaması bulunmadı. Mevcut rol adları kullanıldı: `Student Affairs Coordinator`, `Financial Officer`, `Club Representative`. Başlangıçta 7 etkinlik, 2 kullanıcı, 1 kulüp, 3 rol ve 2 kullanıcı-rol bağı vardı.

Kaynaklarda akademik yıl sınırı veya bütçe/ödeme durum makinesi ayrıntısı tanımlı değildi. Uygulama şu geriye dönük ve açık kararları kullanır:

- Akademik yıl `YYYY-YYYY` biçiminde ve ardışık yıllardan oluşur.
- Bütçe sıfır olabilir; negatif olamaz. Gider ve ödeme tutarı sıfırdan büyük olmalıdır.
- Gider durumları `Draft`, `Pending`, `Approved`, `Rejected`. `Draft` gönderilmeden karara bağlanamaz; yalnızca `Pending` onaylanabilir/reddedilebilir.
- Kısmi ödemeler desteklenir; tek ödeme veya ödemelerin toplamı onaylı gideri aşamaz.
- Yeniden gönderme güvenliği için ödeme başına benzersiz `IdempotencyKey` (UUID) gerekir. Aynı anahtar ve aynı talep/tutar tekrarı mevcut ödeme kaydını döndürür; farklı içerikle anahtar kullanımı reddedilir.
- Talep akademik yılını açıkça seçilen `ClubBudget` belirler. Etkinlik tarihinden akademik yıl türetme kuralı bulunmadığı için tarih aralığından otomatik yıl hesaplanmaz.

## Veritabanı

`database/schema/06_budget_finance.sql` eklemeli ve tekrarlanabilir migration’dır:

- `ClubBudgets`: kulüp/yıl başına tek bütçe, `DECIMAL(19,2)`, Club FK, sıfır ve üzeri CHECK.
- `ExpenseRequests`: etkinlik, kulüp ve bütçe bağlantıları; gider türü/açıklama/tutar; talep eden ve karar veren kullanıcılar; dört durumlu CHECK ve karar metaverisi CHECK. Bileşik FK’ler etkinliğin, kulübün ve bütçenin birbiriyle uyumlu olmasını sağlar.
- `Payments`: onaylı gidere FK, pozitif `DECIMAL(19,2)` tutar, tarih, kaydeden kullanıcı, benzersiz UUID idempotency anahtarı.
- İndeksler: giderleri bütçe/durum, etkinlik/tarih ve ödemeleri gider/tarih bazında listeler.
- `UQ_Events_Event_Club`: Aşama 06 composite FK’si için `Events(EventID,ClubID)` aday anahtarı. Mevcut `EventID` PK’si nedeniyle veri değerleri değişmez.

`dbo.fn_ClubAvailableBudget(@ClubID,@AcademicYear)` tam olarak `BudgetAmount − SUM(Approved expense Amount)` döndürür. `Draft`, `Pending`, `Rejected` ve ödeme toplamları dahil edilmez. Budget bulunmazsa fonksiyon `NULL` döndürür.

İşlemler stored procedure’lerle sınırlandırılmıştır. Bütçe kaydetme ve onaylama aynı `ClubBudgets` satırını `UPDLOCK,HOLDLOCK` ile kilitler; tüm onaylar bütçe kilidini önce alır. Böylece aynı bütçeye eşzamanlı iki onay eski kalan tutarı okuyup birlikte aşım yapamaz. Ödeme kaydı aynı gider talebi satırını kilitler, toplam ödemeyi yeniden hesaplar ve unique idempotency anahtarıyla yinelenen istekleri güvenli hale getirir. Tüm mutasyon prosedürleri hata durumunda transaction’ı geri alır.

SQL nesneleri:

- Fonksiyon: `dbo.fn_ClubAvailableBudget`
- Bütçeler: `dbo.usp_ClubBudget_List`, `dbo.usp_ClubBudget_Save`
- Gider talepleri: `dbo.usp_ExpenseRequest_List`, `dbo.usp_ExpenseRequest_Create`, `dbo.usp_ExpenseRequest_Submit`, `dbo.usp_ExpenseRequest_Decide`
- Ödemeler: `dbo.usp_Payment_List`, `dbo.usp_Payment_Create`

## Flask ve arayüz

`/api/finance` uçları bütçe listeleme/kaydetme, gider listeleme/oluşturma/taslak gönderme/onaylama/reddetme ve ödeme listeleme/oluşturma işlemlerini stored procedure’lere bağlar. Tutarlar Flask’ta `Decimal` olarak doğrulanır; SQL parametreleri bağlanır. SQL Server’ın `520xx` iş kuralı mesajları kontrollü biçimde kullanıcıya döner; sürücü/stack ayrıntıları gösterilmez.

`/finance` ve `/participants` sayfaları oturum açılmadan gösterilmez; oturum yoksa `/login` sayfasına yönlendirilir. Login, e-posta ve parola ile mevcut `dbo.Users` tablosundaki `PasswordHash` değerini Werkzeug doğrulamasıyla kontrol eder ve yalnızca etkin kullanıcı için imzalı Flask oturumunda `user_id` üretir. Oturum yenilemede temizlenip döndürülür. Güvensiz yönlendirme hedefleri kabul edilmez. `SOCIETAS_SECRET_KEY` zorunludur; production HTTPS ortamında ayrıca `SOCIETAS_COOKIE_SECURE=1` ayarlanmalıdır. HttpOnly, SameSite=Lax ve 8 saatlik kalıcı oturum sınırları etkinleştirilmiştir.

Durum değiştiren auth, finans ve katılımcı istekleri CSRF token’ı ister. JSON arayüzleri token’ı `X-CSRF-Token` başlığında gönderir. SQL procedure’leri aktif kullanıcı, rol ve aktif kulüp temsilciliğini sunucu tarafında kontrol eder; arayüz gizleme yetki kontrolü sayılmaz. Test repository enjekte edilebilmesi yalnızca Flask `TESTING` modunda açıktır.

Kişiye özel K5–K10 kural kartı bu aşamanın kapsamı değildir.

## Yedek ve geri dönüş

Migration öncesi `COPY_ONLY`, `CHECKSUM` yedeği alındı ve `RESTORE VERIFYONLY` ile doğrulandı: `database/backups/Societas_pre_asama06_20261125.bak`. Yedek dosyaları `.gitignore` ile izleme dışındadır; tam veritabanı verisi içerir. Geri dönüş gerekirse bu yedek ayrı bir veritabanına restore edilip karşılaştırılabilir; canlı veritabanı üzerine otomatik restore yapılmadı.

## Testler

Başlangıçta `python -m unittest discover -s tests -v`: mevcut 5 Aşama 05 testi geçti.

Gerçek SQL Server kontrolleri `database/tests/06_*.sql` dosyalarında yer alır. `06_setup_finance_test_data.sql` yalnızca adı açıkça etiketlenmiş test kullanıcı/kulüp/etkinlikleri kurar. Ana test betikleri stored procedure, constraint ve fonksiyon davranışını doğrular. Approval ve payment concurrency dosyaları iki ayrı `sqlcmd` sürecinde aynı anda çalıştırılır. Sonunda `06_cleanup_finance_test_data.sql` yalnızca etiketli test fixture’larını siler.

Son doğrulama (2026-11-25):

- Python normal koşu: `python -m unittest discover -s tests -v` — 15 test bulundu, 14 geçti ve fixture gerektiren canlı test bayrağı verilmediği için 1 test atlandı. Gerçek API entegrasyon testi ayrıca `SOCIETAS_RUN_SQLSERVER_TESTS=1` ile çalıştırıldı ve geçti. (Canlı testten önce yeni `/finance` render testi eklendi.)
- `python -m compileall -q app tests` ve `node --check app/static/js/finance.js` başarılı.
- SQL Server: migration uygulandı ve yeniden çalıştırıldı. Bütçe formülü, tutar kontrolleri, status geçişleri, FK/UNIQUE/CHECK’ler, rol erişimi, idempotent payment replay, kısmi ödeme, overbudget reddi ve transaction rollback kontrolleri geçti.
- Eşzamanlı iki 60.000 TL gider onayından biri kabul, biri bütçe aşımıyla reddedildi; kalan kullanılabilir tutar 20.000 TL oldu. Aynı gider için iki paralel 6.000 TL ödeme çağrısından biri kabul, diğeri toplamı aşacağı için reddedildi. Aynı UUID ile iki paralel 1.000 TL istek tek ödeme kaydı üretti.
- Aşama 05 `database/tests/05_verify_event_participants.sql` regresyon betiği 7/7 PASS.
- Test fixture’ları temizlendi: canlı DB’de `ClubBudgets`, `ExpenseRequests`, `Payments` kayıt sayıları 0. Önceki aşama tablolarının sayımları değişmedi (Events 7, Users 2, Clubs 1, EventParticipants 0 ve mevcut kaynak/rol tabloları aynı).
- `git diff --check` başarılı. Tam finans test komutları için `database/tests/06_setup_finance_test_data.sql` ve eşzamanlı SQL dosyaları sıralamasına bakın.

Ek kabul turu (2026-11-25):

- `python -m unittest discover -s tests -v`: 17 bulundu, 16 geçti, opt-in SQL testi standart koşuda 1 kez atlandı.
- `SOCIETAS_RUN_SQLSERVER_TESTS=1` ile canlı Flask API testi gerçek `/login` formu ve etiketli DB kullanıcılarının scrypt parola hash’lerini kullandı; bütçe yazma/listeleme, gider taslağı, rol reddi, gider gönderme/onaylama, ödeme ve bütçe aşımı reddi geçti.
- Aşama 05 SQL doğrulaması ve Aşama 06 constraint, durum, aşım, eşzamanlı onay/ödeme ve aynı idempotency key kontrolleri geçti. SQL concurrency fixture’ında iki 60.000 TL onay talebinden biri 100.000 TL bütçeye karşı kabul edildi; kullanılabilir bakiye 20.000 TL kaldı.
- Gerçek browser E2E çalıştırılamadı: Codex in-app browser localhost Flask servisine `ERR_CONNECTION_TIMED_OUT` verdi; masaüstü Chrome penceresi otomasyon API’siyle kullanılamadı. Bu test geçilmiş değildir.
- Mevcut LocalDB bağlantı kimliği `YUSUF\\yusuf`, DB user `dbo`, `sysadmin=1`, `db_owner=1`; finans tablolarında doğrudan INSERT/UPDATE/DELETE ve prosedür EXECUTE izinleri var. Bu kimlikle stored procedure kontrolleri DB güvenlik sınırı değildir. Bu LocalDB geliştirici yöneticisinin izinlerine dokunulmadı. Ayrı SQL Server uygulama hesabı için kontrollü taslak `database/security/06_finance_app_permissions.sql` dosyasındadır; placeholder değiştirilmeden ve ayrıcalıklı kullanıcıyla çalıştırılmamalıdır.
- Canlı DB’de etkin mevcut hesapların hash biçimi yalnızca algoritma adı bazında sayıldı: 1 `scrypt`, 1 tanınmayan biçim. Login, Werkzeug hash doğrulamasına uymayan hash’leri reddeder; bu hesap güvenli parola yenilemesi yapılana kadar giriş yapamaz. Test hesaplarında parola yalnızca etiketli disposable fixture üzerinde güncellendi.
- Tamamlanmış ve canlı doğrulanmış bir browser E2E bulunmadığından Stage 06 bu kabul turunda **TAMAMLANMADI**.

### Tekrarlanabilir komutlar

> SQL test komutları yalnızca `Societas_A06_Test` üzerinde çalışır. Betikler test veritabanını otomatik oluşturmaz; DBA disposable test DB'sini önceden hazırlamalıdır. `Societas` ve `Societas_Import` hedefleri reddedilir.

```powershell
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas -b -i database/schema/06_budget_finance.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A06_Test -b -i database/tests/06_setup_finance_test_data.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A06_Test -b -i database/tests/06_verify_finance.sql
```

Sonra `06_approve_concurrent_a.sql` ve `06_approve_concurrent_b.sql` dosyalarını iki ayrı terminalde eşzamanlı çalıştırın; aynı şekilde `06_pay_concurrent_a/b.sql` ve `06_pay_same_key_concurrent_a/b.sql` çiftlerini çalıştırın. Ardından:

```powershell
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A06_Test -b -i database/tests/06_assert_concurrency.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A06_Test -b -i database/tests/06_verify_draft_and_overrun.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A06_Test -b -i database/tests/06_verify_finance_checks.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas_A06_Test -b -i database/tests/06_cleanup_finance_test_data.sql
```

Gerçek API entegrasyon testi için fixture’lar kurulu olmalı. PowerShell’de şu komutlarla çalıştırılır:

```powershell
$env:SOCIETAS_RUN_SQLSERVER_TESTS = '1'
.\.venv\Scripts\python.exe -m unittest discover -s tests -p test_finance_live_sqlserver.py -v
```

## Açık kalanlar ve güvenlik sınırı (2026-11-25 tarihli önceki kabul turu)

- Browser E2E tarayıcı/localhost bağlantısı nedeniyle doğrulanmadı. Stage 06 kabulünü tamamlamak için gerçek browser E2E rerun gerekir.
- LocalDB’nin mevcut Windows admin principal’ı doğrudan DML ile prosedür iş kurallarını atlayabilir. Minimum izin taslağı var, ancak uygulama servisi ayrı kimlik olarak çalıştırılmadan bu sınır sağlanmış sayılmaz.
- Production deployment’ta `SOCIETAS_SECRET_KEY` güvenli secret store’dan, `SOCIETAS_COOKIE_SECURE=1` HTTPS arkasında sağlanmalıdır.
- Kullanılabilir bütçe temel fonksiyonu ve aşım koruması hazırdır; bu sonuç kişiye özel K7 kuralının tamamlandığı anlamına gelmez.

## A06 final kapanış — 2026-11-27

### Değişiklikler

- `app/static/js/finance.js`: async submit tamamlandıktan sonra `event.currentTarget` null olduğundan form reset hatası veriyordu. Bütçe ve gider formu submit başında yakalanıp aynı nesne üzerinden serialize/reset ediliyor.
- `app/routes/finance.py` ve `app/routes/participants.py`: SQL Server ODBC hata metnindeki Windows-1252/UTF-8 karışımı Türkçe karakterleri güvenli biçimde düzeltip JSON'a veriyor; hata kodu ve HTTP eşlemesi korunuyor.
- `tests/test_finance.py`, `tests/test_participants.py`: bozuk SQL mesajı regresyon testleri eklendi.
- `database/security/06_finance_app_permissions.sql`: uygulama rolü tüm kullanılan katılımcı/finans prosedürlerini kapsayacak şekilde genişletildi; doğrudan tablo DML yetkisi verilmedi.
- `database/security/provision_local_app_login.ps1`: LocalDB için ayrı `SocietasAppLogin` / `SocietasAppRole` oluşturur, rastgele parolayı kullanıcı CurrentUser DPAPI ile `%LOCALAPPDATA%\Societas\app-login.credential.xml` içinde saklar.
- `scripts/run_app.ps1`: DPAPI credential'ını yalnızca çalışan PowerShell sürecinde `SOCIETAS_DB_CONNECTION` ortam değişkenine alır ve Flask'ı localhost'a bağlar. Parola kodda veya raporda bulunmaz.

### Gerçek tarayıcı E2E kanıtları

Test ortamı Chrome, localhost Flask ve SQL Server 2025 LocalDB idi. Test hesapları yalnızca `CODEX_A06_20261125_*` etiketli fixture'lardı; test parolaları/hesaplar cleanup ile silindi. Kısıtlı SQL hesabıyla E2E tekrarlandı. İlk kısıtlı-hesap browser turunda browser console error/warning sayısı: 0.

| ID | Önkoşul ve işlem | Beklenen / gözlenen sonuç | Durum |
|---|---|---|---|
| A06-BR-01 | Oturumsuz `/finance` açıldı, test coordinator ile login olundu | Login'e yönlendirme; başarılı login sonrası bütçe, gider ve ödeme listeleri yüklendi | PASS |
| A06-BR-02 | Geçerli kulüp/yıl/tutar ile bütçe oluşturuldu ve güncellendi | Başarı sonrası form sıfırlandı; liste DB'deki `10000.00 TL` ve kullanılabilir bakiyeyi gösterdi | PASS |
| A06-BR-03 | Akademik yıl `2026-2028` ile bütçe gönderildi | API reddetti, güvenli doğrulama mesajı gösterildi, bütçe değişmedi | PASS |
| A06-BR-04 | Temsilci `Draft` gider oluşturdu ve “İncelemeye gönder” yaptı | Liste `Draft → Pending` gösterdi; aynı kullanıcı onaylamaya çalışınca HTTP 403 ve okunur mesaj döndü | PASS |
| A06-BR-05 | Mali işler kullanıcısı gideri onayladı ve 50 TL kısmi ödeme girdi | Liste `Approved`, ödenen `50.00 TL`; ödeme geçmişinde tek kayıt | PASS |
| A06-BR-06 | 20.000,01 TL talep oluşturulup onaylanmaya çalışıldı | UI yıllık bütçe hata mesajını gösterdi; talep `Pending` kaldı, kullanılabilir bütçe değişmedi | PASS |
| A06-BR-07 | Onaylı 100 TL gider için 50 TL ödeme butonuna çift tıklandı | Butonun çift gönderim koruması ve idempotency anahtarıyla DB'de tam 1 ödeme kaydı oluştu | PASS |
| A06-BR-08 | Tam aynı idempotency key ile retry | UI anahtarı göstermediği için bu birebir retry UI'dan tetiklenmedi; SQL/API idempotency ve eşzamanlı aynı-key testi aşağıda gerçek DB'de PASS | SQL/API PASS; UI NOT EXERCISED |
| A05-BR-01 | Kısıtlı app SQL login ile etkinliğe kayıt ve aynı kayıt için ikinci gönderim | İlk kayıt `Registered`; duplicate 409 ve düzeltilmiş Türkçe mesaj; DB'de tek satır | PASS |

Gerçek browser akışında ilk deneme, API bütçeyi kaydettiği halde async `event.currentTarget.reset()` hatası gösterdi. Bu kök neden düzeltildi ve bütçe/gider akışları yeniden çalıştırıldı. ODBC kaynaklı `baÄŸlamak`/`KullanÄ±cÄ±nÄ±n` metinleri de kullanıcıya doğru Türkçe gösterilecek şekilde düzeltildi.

İlk double-click DB assertion'ı `Description` yerine gider türü olan `ExpenseType` alanını aradığı için başarısız oldu; kayıt sorgusu doğru test etiketine çevrildi ve gerçek sonuç `1 gider / 1 ödeme` oldu. Test süresince A05/A06/A07 migration'ı yeniden uygulanmadı; mevcut canlı şema nesneleri test edildi. Bu kapanışta yeni tablo/schema migration'ı olmadığından yeni tam DB yedeği alınmadı; değişiklikler uygulama SQL login/role ve etiketli, cleanup edilen test satırlarıyla sınırlıdır. A07 öncesi `.bak` dosyasının önceki `RESTORE VERIFYONLY` kanıtı A07 raporundadır; bu turda yedek yeniden doğrulanmadı.

### Regresyon sonuçları

- A05: `test_participants.py` **7/7 PASS**; `05_verify_event_participants.sql` **7/7 PASS**; kısıtlı DB kimliği ile browser register/duplicate akışı PASS.
- A06: `test_finance.py` **13/13 PASS**; canlı Flask/SQL API **1/1 PASS**; `06_verify_finance.sql`, `06_verify_draft_and_overrun.sql`, `06_verify_finance_checks.sql` PASS.
- A06 concurrency: onay, farklı kısmi ödemeler, aynı idempotency key ödeme eşzamanlı çiftlerinin üçü de assertion ile PASS. İlk yanlış sıra denemesinde `06_verify_draft_and_overrun.sql`, bu betiğin önce concurrency fixture'larını beklediği için başarısız oldu; tam belirlenen sıra ile tekrar çalıştırılınca PASS. Uygulama hatası değildi.
- A07: canlı SQL/K5–K10 ve concurrency paketi **9/9 PASS**.
- Birleşik Python: `python -m unittest discover -s tests -v` — **30 bulundu, 20 PASS, 10 SKIP, 0 FAIL**. SKIP'lerin tamamı standart koşuda opt-in canlı A06/A07 bağlantısı kapalı olduğu için; bu canlı paketler ayrıca çalıştırıldı.
- `python -m compileall -q app tests`, finans/katılımcı `node --check`, `git diff --check`: PASS.

### DB app hesabı ve veri durumu

LocalDB'de `SERVERPROPERTY('IsIntegratedSecurityOnly')=0` doğrulandı. `SocietasAppLogin` SQL_LOGIN, `SocietasAppRole` üyesidir; canlı bağlantıda `ORIGINAL_LOGIN()` ve `USER_NAME()` uygulama hesabı döndü; `sysadmin=0`, `db_owner=0`. Bütçe/gider/ödeme procedure'leri, authentication ve participant read/register procedure akışları bu hesapla çalıştı. Kolon kapsamlı `Users` ve `EventParticipants` SELECT ve 10 uygulama procedure'ünde EXECUTE verildi. Doğrudan `DELETE dbo.Users`, `INSERT dbo.Payments`, `ALTER TABLE dbo.Payments` reddedildi. İzin verilmeyen `Users.CreatedAt` okuması da reddedildi. Önceki Windows admin `YUSUF\yusuf`, `dbo`, `sysadmin=1`, `db_owner=1` olarak kaldı.

Son cleanup sonrası sayımlar: `ClubBudgets=0`, `ExpenseRequests=0`, `Payments=0`, `EventParticipants=0`, `Events=7`, `Users=2`, `Clubs=1`, `HallAllocations=2`. Yalnızca `CODEX_A06_20261125_*` test verileri silindi.

### A06 ve A08 kararı

- **Aşama 06 finans kabulü: KABUL EDİLDİ.** Gerçek tarayıcı iş akışları, kısıtlı SQL principal'ı, overbudget rollback, rol reddi, double-submit, SQL/API ve eşzamanlılık testleri geçti.
- **Aşama 05–07 regresyonu: PASS.** A07 kural matrisi/iş kuralları değişmedi; test raporuna yeni kapanış sonuçları işlendi.
- **Aşama 08: KOŞULLU.** Bir etkin mevcut kullanıcının parola hash'i Werkzeug biçiminde değil ve login'i reddediliyor; parola yenilemesini yetkili kullanıcı/işletim sahibi yapmalı. SQL Server 2016 runtime da bu makinede yok; canlı kanıt SQL Server 2025 LocalDB/compatibility 170'tendir. Kullanıcı hesabı erişimi gerekli değilse bu kullanıcı hesabının sahip tarafından sıfırlanması/kapalı olarak teyidi ve hedef SQL Server 2016 testi A08 başlangıcında açık iş olarak tutulmalıdır.

### Tekrarlama

```powershell
# Yerel LocalDB app login'i provision et/yenile; credential DPAPI CurrentUser ile korunur.
.\database\security\provision_local_app_login.ps1

# Uygulamayı kısıtlı SQL login'iyle yalnızca localhost'ta başlat.
.\scripts\run_app.ps1 -Port 5059

# Standart ve canlı testler
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
# A06 live test: set SOCIETAS_RUN_SQLSERVER_TESTS=1 only after both
# SOCIETAS_DB_CONNECTION and SOCIETAS_TEST_FIXTURE_CONNECTION target
# Societas_A06_Test with Encrypt=yes and TrustServerCertificate=no.
.\.venv\Scripts\python.exe -m unittest discover -s tests -p 'test_finance_live_sqlserver.py' -v
# A07 live tests require the isolated a07-db,1433 Compose environment;
# follow docs/ASAMA_09_KULLANIM.md. Do not point either suite at Societas or Import.
```

Güvenlik hesabı ayrıntısı: [veritabanı app hesabı raporu](VERITABANI_UYGULAMA_HESABI_GUVENLIK.md).

### İstenen portta gerçek tarayıcı ve HTTP kanıtı — 2026-11-27

Bu turda `http://127.0.0.1:5057/finance` gerçek browser tabında tekrarlandı. Mevcut Flask dev-server süreci kapatılmadan önce PID/komut satırıyla Societas olduğuna bakıldı; 5057 `scripts/run_app.ps1 -Port 5057` ile DPAPI korumalı `SocietasAppLogin` bağlantısıyla yeniden açıldı (`Debug mode: off`). 5057 server stdout access log satırları ham HTTP status kanıtıdır; tarayıcı konsolunda error/warn yoktu. Kullanılan dört kullanıcı/kulüp/etkinlik yalnızca `CODEX_A06_20261125_*` disposable fixture'larıydı.

| Browser işlemi | 5057 access logundan gerçek HTTP kodu | Gövde / UI ve SQL sonucu |
|---|---:|---|
| Oturumsuz `GET /finance`; login'e yönlendirme | 302; ardından `GET /login?next=/finance?` 200 | Giriş formu yüklendi. Başarılı login `POST /login` 302, ardından `/finance` 200. |
| Koordinatör bütçe kaydı | `POST /api/finance/budgets` **201** | Liste 10.000,00 TL bütçe / 10.000,00 TL kullanılabilir tutarı gösterdi. |
| Temsilci ekranı ve yetki sınırı | Liste API'leri budgets/expenses **200**; payments **403**. Talep `POST /api/finance/expenses` **201**; temsilcinin `POST /api/finance/expenses/171/approve` denemesi **403**. | Gider `#171`, 100 TL ve Pending olarak göründü. Onay reddinde kullanıcıya `Gider talebini karara bağlamak için finans yetkisi gerekir.` gösterildi; Pending kaldı. |
| Finans onayı | `POST /api/finance/expenses/171/approve` **200** | Liste Approved oldu, kullanılabilir bütçe 9.900,00 TL'ye indi. |
| 50 TL kısmi ödeme | `POST /api/finance/payments` **201** | Liste ve ödeme geçmişi gider #171 için 50,00 TL gösterdi. |
| 60 TL fazla ödeme | `POST /api/finance/payments` **400** | Gerçek JSON error mesajı UI'da `Ödeme toplamı onaylanmış gider tutarını aşamaz.` olarak göründü; geçmişteki 50 TL değişmedi. |

Canlı Flask/SQL API test client'ı da HTTP response object'lerini ve JSON gövdelerini yazdırdı: budget create 201; expense create 201; yetkisiz approval 403; draft submit 200; finance approval 200; payment create/partial 201; fazla ödeme 400 ve `{"error":"Ödeme toplamı onaylanmış gider tutarını aşamaz."}`; overbudget approval 400. Böylece durum kodları UI mesajından çıkarılmadı; gerçek 5057 access logu ve test client response'larından alındı.

Bağımsız LocalDB sorgusu: `ExpenseRequestID=171`, `Amount=100.00`, `Status=Approved`, açıklama `__A06_BROWSER_5057_FINAL__`; `PaymentID=78`, gider 171, `PaymentAmount=50.00`, not `__A06_BROWSER_5057_FINAL_PAYMENT__`; bütçe `10000.00`, kullanılabilir `9900.00`. `06_cleanup_finance_test_data.sql` sonrasında `ClubBudgets=0`, `ExpenseRequests=0`, `Payments=0`, `EventParticipants=0`, `Events=7`, `Users=2`, `Clubs=1`, `HallAllocations=2` doğrulandı.

### Daha sonraki erişilebilirlik kontrolü

Raporu güncellerken `127.0.0.1:5057/finance` yeniden kontrol edildi; bu Codex çalışma bağlamında 5057'de dinleyen süreç bulunmadı ve HTTP isteği 5 saniyede zaman aşımına uğradı. `scripts/run_app.ps1 -Port 5057` başlatma denemesi, bu bağlamın izole `LOCALAPPDATA` alanında DPAPI credential dosyası bulunmadığı için durdu (`App login credential not found`). `sqllocaldb info` da sandbox hesabından LocalDB instance registry'sine erişemedi. Bu nedenle önceki gerçek Chrome/5057 E2E kanıtı geçerlidir ve yukarıda tarihlenmiştir; ancak mevcut bağlamda server'ı yeniden başlatma veya browser E2E'yi tekrar etme **BLOCKED** durumundadır. Bu erişilebilirlik kontrolü başarılı test sayılmamıştır.
