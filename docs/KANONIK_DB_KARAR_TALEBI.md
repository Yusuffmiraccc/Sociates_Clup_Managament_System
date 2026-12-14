# Societas kanonik veritabanı kararı — veri sahibi / DBA talebi

**Karar bekliyor.** Lütfen aşağıdaki noktaları onaylayıp bu dosyaya yanıt ekleyin. Bu karar gelene kadar hiçbir DB hedefi değiştirilmemeli, veri kopyalanmamalı/birleştirilmemeli ve iki DB üzerinde migration çalıştırılmamalıdır.

## Karar

1. İş kayıtları için kanonik kaynak hangisidir: **`Societas`**, **`Societas_Import`** veya **ikisi de değil**?
2. Karar hangi yetkili sistem/iş sahibi tarafından veriliyor ve geçerlilik tarihi nedir?
3. Seçilen DB'ye yazan uygulama/servisler hangileri? Diğer DB'ye yazma durdurulmuş mudur?
4. Kullanıcı/rol, bütçe, olay/katılım, kaynak tahsis denetimi, audit log ve imza anahtarı verileri için korunacak kimlik ve birleştirme politikası nedir?

## İnceleme kanıtı

- `.env`/Compose etkin hedefi `Societas_Import` gösteriyor.
- `.env.example`, README temiz kurulum akışı, `database/create_database.sql` ve migration guard'ları `Societas` hedefliyor.
- İki DB aynı SQL örneğinde çevrimiçi; 28 uygulama tablosunun kolon/constraint eşlemesi önceki salt okunur raporda aynı bulundu, ancak nesne tanımları ve satırlar aynı değil.
- `Societas_Import`'ta 25 ek procedure, 4 view (üç view placeholder), dokuz placeholder procedure ve üç fazla ikincil index bulundu. `usp_Club_List` imzası ayrışıyor. Ortak 56 procedure, 32 trigger ve 2 function'ın ham definition hash'leri farklı; normalize edilmiş tam gövde diff'i tamamlanmadı.
- `Societas` / `Societas_Import` tablo sayımları ve hassas olmayan içerik parmak izleri farklı. Örnek: `ResourceAllocationAudit` 701/559, `AuditLogs` 29/2, `AuditSigningKeys` 1/0, `Users` 2/3, `UserRoles` 2/3. Kişi veya satır değerleri bu talepte paylaşılmıyor.
- `SocietasAppLogin`, `Societas_Import` içinde `db_owner`; `Societas` içinde değil. Bu fark, yetki/işletim riskini etkiliyor.
- `Societas_A11_Test` ayrı test veritabanı; kanonik veri kaynağı değildir.

Tam sayımlar, FK/constraint, index ve nesne adı bulguları [Aşama 2.1 karşılaştırma raporunda](ASAMA_02_1_KANONIK_DB_KARARI.md) bulunur.

## Gerekli kanıtlar

Kararla birlikte, hassas değerler paylaşılmadan şu kaynakları belirtin:

- Yetkili iş sisteminin/DB sunucusunun adı ve uygulama üretim bağlantısını onaylayan deployment kaydı.
- Her DB'nin son onaylı backup/restore kaydı ve onu kimin hangi kaynaktan oluşturduğu.
- Son yazma zamanı ve her DB'ye yazan istemci/servis listesi.
- Varsa onaylı veri mutabakatı, iş sahibi imzası veya migration/import manifest'i.
- Hedef seçildikten sonra kullanılacak uygulama login/rol izin sahibi ve yönetici kurtarma yolu.

Kayıt kimliklerini, kullanıcı e-postalarını, parola hash'lerini veya audit imza anahtarlarını e-posta/sohbet yanıtına eklemeyin. Gerekiyorsa yalnız yetkili DBA kanalında, erişim kontrollü bir mutabakat çıktısı sağlayın.

## Sonraki kontrollü adım

Karar ve kanıtlar alındıktan sonra iki DB'nin yedek kopyalarında normalize SQL diff'i ve PK/FK tutarlılığı tamamlanmalı; merge/taşıma gerekip gerekmediği yazılı olarak onaylanmalı. Ardından ayrı disposable klonda migration, izin matrisi ve uygulama regresyonu doğrulanmalı. Bu adımlar ayrı bir geçiş onayı ve planı gerektirir.
