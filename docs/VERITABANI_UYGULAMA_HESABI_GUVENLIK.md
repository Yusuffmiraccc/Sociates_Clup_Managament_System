# Veritabanı uygulama hesabı ve izin doğrulaması

Tarih: 27 Kasım 2026  
Ortam: SQL Server 2025 Express LocalDB 17.0.4025.3, Societas compatibility 170, Windows ODBC Driver 18.

## Sonuç

Yerel Flask uygulaması için ayrı `SocietasAppLogin` SQL login'i ve `SocietasAppRole` veritabanı rolü oluşturuldu. Uygulama `scripts/run_app.ps1` ile başlatıldığında `SOCIETAS_DB_CONNECTION` üzerinden SQL login kullanır. Canlı bağlantıdan alınan değerler:

| Kontrol | Sonuç |
|---|---|
| `ORIGINAL_LOGIN()` | `SocietasAppLogin` |
| `USER_NAME()` | `SocietasAppLogin` |
| `sysadmin` | 0 |
| `db_owner` | 0 |
| Rol | `SocietasAppRole` |
| Yönetici `YUSUF\yusuf` | `dbo`, sysadmin=1, db_owner=1; izinleri değiştirilmedi |

## İzin kapsamı

Uygulama kimliği yalnızca parola doğrulaması ve katılımcı listesinin gerektirdiği sütunları okuyabilir:

- `dbo.Users(UserID, FullName, Email, PasswordHash, IsActive)`
- `dbo.EventParticipants(EventParticipantID, EventID, UserID, Status, CreatedAt, UpdatedAt)`

Flask repository'lerinin çağırdığı stored procedure'lere `EXECUTE` verildi:

- Katılımcılar: `usp_EventParticipant_Register`, `usp_EventParticipant_SetStatus`
- Bütçe: `usp_ClubBudget_List`, `usp_ClubBudget_Save`
- Gider: `usp_ExpenseRequest_List`, `usp_ExpenseRequest_Create`, `usp_ExpenseRequest_Submit`, `usp_ExpenseRequest_Decide`
- Ödeme: `usp_Payment_List`, `usp_Payment_Create`

Rolde doğrudan tablo INSERT/UPDATE/DELETE, `ALTER`, `CONTROL`, schema değiştirme, migration çalıştırma, `db_owner` veya `sysadmin` yetkisi yoktur. Stored procedure'ler aynı dbo sahiplik zincirinde gerçek uygulama işlemlerini yapar.

## Gerçek izin kanıtları

DPAPI credential ile yapılan canlı bağlantıda:

- Uygulama principal'ı doğru adla ve `sysadmin=0`, `db_owner=0` olarak doğrulandı.
- `Users` için gerekli sütun okuması ve A06/A05 stored procedure'leri çalıştı. Flask browser E2E'de bütçe kaydetme, gider oluşturma/gönderme/onaylama, kısmi ödeme, katılımcı kaydı ve finance rolü dışındaki onay reddi gerçekleşti.
- `DELETE dbo.Users WHERE 1=0`, doğrudan `INSERT dbo.Payments ...` ve `ALTER TABLE dbo.Payments ...` izin hatasıyla reddedildi.
- `SELECT COUNT(*) FROM dbo.Users` da verilmemiş `Users.CreatedAt` sütunu nedeniyle reddedildi; kolon kapsamlı izinler tüm tabloyu açmıyor.
- Önceki Windows admin ile son doğrulama `YUSUF\yusuf`, `dbo`, `sysadmin=1`, `db_owner=1` döndürdü.
- Testte uygulama kimliğinin veya yönetici hesabının izinleri sonradan değiştirilmedi.

## LocalDB ve credential yönetimi

Canlı sorguda `SERVERPROPERTY('IsIntegratedSecurityOnly')=0` çıktı; bu instance SQL login kabul ediyor. Microsoft LocalDB belgesi LocalDB'yi geliştiriciye yönelik user-instance olarak tanımlar; shared LocalDB erişimi için diğer Windows kullanıcılarına login gerekir. Bu projede aynı instance sahibi Windows hesabı üzerinden SQL login ayrı bir DB principal'ı olarak kullanıldı. LocalDB dosyalarının OS düzeyindeki sahibi ve sysadmin geliştirici hesabı aynı Windows hesabında kaldığından bu model, ayrı Windows hizmet hesabı kullanan production SQL Server'ın OS izolasyonuna eşdeğer değildir. Shared production SQL Server'da DBA'nın ayrı hizmet kimliğini ve `06_finance_app_permissions.sql` minimum rolünü kullanması gerekir. [Microsoft: SQL Server Express LocalDB](https://learn.microsoft.com/en-us/sql/database-engine/configure-windows/sql-server-express-localdb?view=sql-server-ver17)

SQL login parolası kriptografik rastgele üretilir, raporlanmaz ve repo içinde bulunmaz. `provision_local_app_login.ps1` bunu Windows CurrentUser DPAPI ile `%LOCALAPPDATA%\Societas\app-login.credential.xml` içinde saklar. `run_app.ps1` secret'ı yalnızca başlattığı Flask process'inin ortam değişkenine verir ve web server'ı `127.0.0.1` adresine bağlar. DPAPI dosyası kullanıcı profilinde repo dışında tutulur; başka Windows hesabında açılamaz. Yerel ortamı yeniden provision etmek, login parolasını yeniler; çalışmakta olan Flask süreci yeniden başlatılmalıdır.

## Güvenli tekrar çalıştırma

```powershell
.\database\security\provision_local_app_login.ps1
.\scripts\run_app.ps1 -Port 5000
```

Shared SQL Server'a taşırken LocalDB provisioning script'i kullanılmamalı; DBA önceden onaylanan Windows service login'ini `database/security/06_finance_app_permissions.sql` içindeki placeholder'a bağlamalı ve migration yetkisini ayrı DBA kimliğinde tutmalıdır. Production `SOCIETAS_SECRET_KEY` secret store'dan verilmeli ve HTTPS arkasında `SOCIETAS_COOKIE_SECURE=1` açılmalıdır.

## Geri dönüş

Uygulamayı durdurduktan sonra DBA `SocietasAppLogin` rol üyeliğini kaldırabilir, `SocietasAppRole` grants/user/login nesnelerini silebilir ve `%LOCALAPPDATA%\Societas\app-login.credential.xml` dosyasını kaldırabilir. Bu geri dönüş mevcut `YUSUF\yusuf` yönetici erişimini değiştirmez.

## 2026-11-27 yeniden doğrulama

- `app/repositories/participants.py::connect()` artık `SOCIETAS_DB_CONNECTION` yoksa `RuntimeError` verir; eskisi gibi sessizce `Trusted_Connection=yes` ile Windows yöneticisine düşmez. İki yeni birim kontrolü eksik yapılandırmayı reddettiğini ve açık env değerini kullandığını doğruladı.
- Port 5057'deki Societas Flask süreçleri komut satırıyla doğrulandı; yalnızca bu Flask/reloader süreçleri durduruldu ve `scripts/run_app.ps1 -Port 5057` ile DPAPI credential kullanılarak tekrar başlatıldı. Gerçek Chrome üzerinden login, bütçe, gider, onay ve ödeme işlemleri bu sunucuda geçti. Access log HTTP kodları ve DB kayıtları A06 kapanış raporundadır.
- DPAPI credential ile kurulan ODBC bağlantısında `ORIGINAL_LOGIN()=SocietasAppLogin`, `USER_NAME()=SocietasAppLogin`, `sysadmin=0`, `db_owner=0` döndü. İzinli `Users(UserID,FullName,Email,IsActive)` okuması ve `usp_ClubBudget_List` çalıştı.
- Aynı principal altında `DELETE dbo.Users WHERE 1=0`, doğrudan `INSERT dbo.Payments`, tüm `Users` kolonlarına `COUNT(*)` erişimi ve transaction içindeki DDL probe reddedildi. DDL testi şema değiştirmeden tamamlandı.
- Yönetici erişimi ayrıca doğrulandı: `YUSUF\yusuf`, `dbo`, `sysadmin=1`, `db_owner=1`; hiçbir server/database role üyeliği değiştirilmedi.
- Çalışan default instance SQL Server 2022 (16.0.1220.3) ve LocalDB SQL Server 2025 (17.0.4025.3, compatibility 170) olarak doğrulandı. `Societas` yalnızca LocalDB'de bulundu. SQL Server 2016 runtime kurulu değil; 2016 hedefi **BLOCKED** durumda.
