# Aşama 13 — Kimlik Doğrulama ve Yetkilendirme

## Uygulama

- Giriş mevcut `Users.Email`, `PasswordHash`, `IsActive` alanlarını kullanır. Parola karşılaştırması Werkzeug hash doğrulamasıyla yapılır; devre dışı hesaplar kabul edilmez. Başarısız girişte genel hata verilir.
- Başarılı kimlik doğrulamasından sonra Flask yeni oturum açar ve rol bilgisi SQL Server'dan alınana kadar oturum vermez. Rol sorgusu hata verirse giriş `503`, etkin uygulama rolü yoksa `403` ile reddedilir.
- `app.authorization` her korumalı istekte güncel rolü tekrar SQL Server'dan çözer. İmzalı SQL aktör bağlamı oturumdaki kullanıcıya bağlanır; oturumda saklanan `roles` değeri tek başına yetki sağlamaz.
- Rol adları veritabanındaki değerlerle eşleşir: `Student Affairs Coordinator`, `Club Representative`, `Financial Officer`. `Finance Officer` adı mevcut DB’de bulunmadığından eşleme/yeniden adlandırma yapılmamıştır.
- Flask rol politikaları işlem erişimini sınırlar. Kulüp üyeliği, kayıt sahipliği ve kulüp bazlı satır kapsamı mevcut SQL prosedürlerinde kalır; istekten gelen `club_id` bu DB kurallarını atlayamaz.
- A10 imzalı audit bağlamıyla çalışan `dbo.usp_Auth_CurrentRoles` prosedürü güncel aktif kullanıcının rollerini döndürür. `SocietasAppRole` yalnızca bu prosedür için `EXECUTE` aldı; rol tablolarına doğrudan SELECT izni verilmedi.

## Kurulum

Mevcut veritabanına geçiş bu görevde yedek alındıktan sonra `database/schema/12_auth_authorization.sql` ve `database/security/12_auth_authorization_app_permissions.sql` dosyaları `sqlcmd` ile, `GO` batch ayraçları korunarak uygulandı. Yeni kurulum akışı `scripts/setup_database.ps1` içine iki dosyayı A01–A11 kaynak kurulumlarından sonra ekler.

Geliştirme ortamı için `.env.example` içindeki yapılandırmayı `.env` dosyasına kopyalayın; gerçek değerleri bu dosyaya yazıp Git'e eklemeyin. Üretim ortamında `SOCIETAS_ENV=production` ayarlayın ve uygulamayı HTTPS üzerinden sunun. `SOCIETAS_COOKIE_SECURE` tanımlanmamışsa üretimde `Secure` çerezi etkinleşir; yerel HTTP geliştirmede etkin değildir. `SECRET_KEY` uygulama başlangıcında zorunludur ve audit imzası için en az 32 bayt olmalıdır.

```powershell
docker compose build web
docker compose up -d web
```

## Güvenlik ve bilinen sınırlar

- Durum değiştiren cookie tabanlı istekler CSRF tokenı ister; giriş POST'u da bu kapsamdadır. Oturumda `HttpOnly`, `SameSite=Lax`, 8 saatlik ömür ve sabit oturum son tarihi bulunur.
- Flask oturumu imzalı istemci tarafı çerezidir. Logout tarayıcıdaki oturumu temizler; ele geçirilmiş eski bir çerezi sunucu tarafında iptal eden ayrı bir oturum deposu/iptal listesi mevcut şemada yoktur. Bu aşama yeni tablo veya bağımlılık eklemedi.
- DB rol tablosu adlarında finans rolü `Financial Officer` şeklindedir. Finans rol ataması mevcut bir kullanıcıya eklenmedi.
- Başarılı canlı login, geçerli gerçek kullanıcı parolası gerektirdiğinden bu ortamda denenmedi. Canlı başarısız login akışı ve audit kaydı denendi; başarılı akış testlerde sahte repository ile doğrulandı.
- Kulüp bazlı sınırlandırmayı uygulayan mevcut SQL prosedürleri korunmuştur. Bu çalışmada bağımsız kulüp fixture'larıyla tüm canlı A08/A09 izolasyon testleri yeniden çalıştırılmadı.

## Doğrulama

`tests/test_authorization.py` giriş, CSRF, güncel rol kaynağı, rol yokluğu, DB hata davranışı, logout, koordinatör ve finans rolü izinlerini sınar. Tüm testler konteyner Python ortamında şu komutla çalıştırılabilir:

```sh
python -m unittest discover -s tests -p 'test_*.py' -v
```

Canlı DB entegrasyon testleri ayrı çevre değişkenleri ve güvenli fixture koşulları gerektirdiğinden normal regresyon komutunda atlanabilir.
