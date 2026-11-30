# Aşama 08 — Kulüpler Arası İş Birliği

## Kurulum sırası

Yedekleme, ortam doğrulama ve veritabanı değişikliği kurallarınızı uyguladıktan sonra `Societas` veritabanında, ayrıcalıklı yönetim oturumuyla şu betikleri sırayla çalıştırın:

1. `database/schema/08_collaborations.sql`
2. `database/security/08_collaboration_app_permissions.sql`

İlk betik ön koşul tablolarını denetler; eksikler varsa hata verir. Üç A08 tablosu, bir trigger ve prosedürleri oluşturur veya günceller. Mevcut kayıtları silmez. İkinci betik uygulama rolüne yalnızca A08 prosedürleri için `EXECUTE` verir; A08 tablolarına doğrudan `SELECT`, `INSERT`, `UPDATE` veya `DELETE` vermez. Uygulama rolü aynı `dbo` şemasındaki prosedürlerin sahiplik zincirini kullanır.

## Uygulamayı çalıştırma

Mevcut `.env` içinde güvenli `SOCIETAS_SECRET_KEY` ve `SOCIETAS_DB_CONNECTION` değerlerini yapılandırın. SQL bağlantısı uygulama login'iyle ve doğru SQL Server ODBC sürücüsüyle oluşturulmalıdır. Bu dosyada parola veya bağlantı dizesi örneği bulunmaz.

```powershell
\.venv\Scripts\python.exe -m flask --app app:create_app run --host 127.0.0.1 --port 5057
```

Oturum açtıktan sonra `/collaborations` sayfasını kullanın. Yetkili temsilci başlatan kulübünü seçer; SQL prosedürü kullanıcının aktif temsilci üyeliğini ve rolünü doğrular. Sonra başka aktif kulüpleri davet eder. Davet edilen kulübün temsilcisi kabul veya ret yanıtı verir. Kabul edilen kulüp için görev oluşturulur; görev durumları `Open → InProgress/Blocked → Completed` geçişlerine göre ilerler. Başlatan kulübün temsilcisi iş birliğini `Completed` veya `Cancelled` durumuna kapatabilir.

## Doğrulama

```powershell
.\.venv\Scripts\python.exe -m unittest tests.test_collaborations -v
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
node --check app/static/js/collaborations.js
```

A08 SQL entegrasyon doğrulaması için tercihen yalıtılmış SQL Server test veritabanında `database/tests/08_verify_collaborations.sql` betiğini çalıştırın. Betik benzersiz GUID etiketli test kullanıcı/kulüp/etkinlik kayıtları oluşturur ve başarıda veya hatada yalnızca bu etiketli kayıtları temizler. Gerçek `Societas` veritabanında çalıştırmadan önce yedek alın ve betik içeriğini inceleyin. Standart Python API testleri canlı DB kullanmaz; A05–A07 canlı testleri ayrıca kendi opt-in ve fixture koşullarına bağlıdır.
