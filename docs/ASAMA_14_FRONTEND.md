# Aşama 14 — Frontend entegrasyonu

## Tamamlananlar

- Mevcut Flask/Jinja ekranlarına ortak responsive CSS ve rol bazlı üst navigasyon eklendi.
- Ana panel, oturum açmış kullanıcının mevcut rolüne göre modül bağlantılarını gösterir. Toplu dashboard endpoint'i olmadığı için gerçek olmayan sayaçlar gösterilmez.
- Rapor ekranı, Aşama 11'deki dört mevcut rapor endpoint'ini kullanır; sadece her raporun desteklediği filtreleri sunar ve JSON verisini tabloya dönüştürür.
- Katılımcı ekranı, kullanıcının erişebildiği etkinlikleri listeler; seçilen etkinliğin katılımcılarını yükler ve mevcut kayıt endpoint'ini kullanır.
- Giriş sonrası varsayılan yönlendirme ana paneldir. Güvenli `next` doğrulaması, oturum, rol, CSRF ve SQL iş kuralları korunur.

## Doğrulama

- `python -m unittest discover -s tests -v`: 112 test geçti, SQL Server'a bağlı 14 canlı test ortam/izin gereksinimi nedeniyle atlandı.
- JavaScript `node --check`, Python `compileall`, `git diff --check`: başarılı.
- Test istemcisiyle dokuz oturumlu sayfanın render edilmesi: başarılı.
- Flask geliştirme sunucusu `127.0.0.1:5057` üzerinde başladı. Bu çalışma ortamından localhost HTTP isteği bağlantı zaman aşımına uğradığı için gerçek HTTP yanıtı, tarayıcı konsolu ve görsel E2E doğrulaması yapılamadı.
- SQL Server raporları ve canlı veri akışları bu aşamada doğrulanmadı; bunun için yapılandırılmış SQL Server ve uygulama hesabı gerekir.

## Çalıştırma

Depo kökünde `.env` ayarlarını tamamlayıp README'deki **Lokal Python ile** adımlarını izleyin. Uygulama varsayılan olarak `http://127.0.0.1:5057/login` adresinde sunulur. SQL Server ve gerekli şema/izinler olmadan veriye bağlı ekranlar gerçek kayıt yükleyemez.
