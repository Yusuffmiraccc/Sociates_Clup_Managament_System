# Societas — Aşama 05: Katılımcılar (veritabanı)

## Kapsam ve canlı şema incelemesi

Bu aşama yalnızca SQL Server katılımcı şeması ve veritabanı testlerini kapsar. Depoda ayrı bir Aşama 05 gereksinim belgesi bulunmuyor; gereksinim kaynağı etkinlik katılımcı kayıtları ile yinelenen kayıtların önlenmesidir. Mevcut SQL tasarımında katılım için sabit durum değerleri tarif edilmediği için migration, önceki taslakta kullanılan `Registered`, `Cancelled`, `Attended` değerlerini CHECK ile sınırlar. İptal kaydı silinmez; aynı `(EventID, UserID)` satırının durumu güncellenebilir.

2026-11-25'te salt okunur sorgularla canlı `(localdb)\MSSQLLocalDB` / `Societas` şeması doğrulandı:

- `dbo.Events.EventID`: `INT IDENTITY`, `PK_Events`.
- `dbo.Users.UserID`: `INT IDENTITY`, PK.
- `dbo.Events` kullanıcıya `CreatedByUserID` ve `ReviewedByUserID` ile bağlı. Bu ilişkiler etkinlik yaratıcısı/onaylayıcısı içindir; katılımcı ilişkisi değildir.
- `dbo.EventParticipants` yoktu. Aynı işi yapan mevcut katılımcı tablosu, FK, UNIQUE/CHECK kuralı ya da indeksi yoktu.
- Canlı DB'de 7 Events, 2 Users ve diğer önceki aşama tabloları bulunuyordu. `Events` ve `Users` mevcut kayıtları korundu.

Codex'in sandbox terminali LocalDB kullanıcı kayıt defterine erişemediği için `sqllocaldb info` başarısız olmuştu. Onaylı genişletilmiş terminal bağlamında aynı Windows hesabıyla `sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas` bağlantısı başarılı oldu. SSMS sunucu adı ile veritabanı adı ayrımı teyit edildi: sunucu `(localdb)\MSSQLLocalDB`, veritabanı `Societas`.

## Migration ve veri modeli

`database/schema/05_create_event_participants.sql` idempotent, eklemeli bir migration'dır. `dbo.EventParticipants` alanları:

- `EventParticipantID INT IDENTITY` birincil anahtar.
- `EventID INT` → `dbo.Events(EventID)` FK.
- `UserID INT` → `dbo.Users(UserID)` FK.
- `Status NVARCHAR(20)` varsayılanı `Registered`; izin verilen değerler `Registered`, `Cancelled`, `Attended`.
- `CreatedAt`, `UpdatedAt` `DATETIME2(7)`; varsayılanı `SYSDATETIME()` ile mevcut veritabanı geleneğine uyumlu.
- `UNIQUE(EventID, UserID)`, aynı kullanıcının aynı etkinlikte ikinci satırını engeller. İptal sonrası yeniden kayıt yeni satır değil, mevcut satır durumunun tekrar `Registered` yapılmasıdır.
- Listeleme için `(EventID, Status)` indeksi; `UserID`, `CreatedAt` dahil sütunları.

Migration `Events/EventID` ve `Users/UserID` önkoşullarını doğrular. Mevcut verileri silmez veya değiştirmez. Bu migration'da trigger/procedure gerekmez; ilişki ve tekillik kuralları doğrudan constraint ile korunur.

## Yedekleme

Migration öncesi `COPY_ONLY`, `CHECKSUM` yedeği alındı:
`database/backups/Societas_pre_asama05_20261125.bak`

`RESTORE VERIFYONLY ... WITH CHECKSUM` başarılı oldu. Yedek 850 sayfayı kapsıyor. Bu yedek migration öncesi geri dönüş noktasıdır.

## Veritabanı testleri

Canlı SQL Server testleri `database/tests/05_verify_event_participants.sql` dosyasında; aşağıdaki senaryoları yalnızca transaction içinde çalıştırdı ve her durumda `ROLLBACK` ile test satırlarını temizledi:

1. Var olan event ve user ID'leriyle geçerli katılımcı ekleme.
2. Var olmayan event ve user için FK ihlali.
3. Aynı event/user çifti için ikinci insert'in UNIQUE ihlali.
4. Aynı etkinliğe farklı kullanıcı ekleme.
5. Desteklenmeyen status değerinin CHECK ihlali.
6. PK, FK, UNIQUE, CHECK ve indeks metaverisinin doğrulanması.
7. Migration'ın ikinci kez çalıştırılması ve önceki tablo satır sayılarının korunması.

Sonuçlar (2026-11-25): 7/7 test grubu PASS. Geçerli kayıt ve varsayılan durum, iki FK ihlali, UNIQUE tekrarı, aynı etkinliğe farklı kullanıcı, geçersiz status CHECK'i ve FK/UNIQUE/CHECK/indeks metaverisi doğrulandı. Test satırları rollback edildi ve `EventParticipants` satır sayısı 0 kaldı. Migration ikinci kez hatasız çalıştı. Önceki tabloların sayımları değişmedi: ClubMemberships 1, Clubs 1, Equipment 2, EquipmentAllocations 3, Events 7, EventTypes 3, HallAllocations 2, Halls 2, ResourceAllocationAudit 4, Roles 3, UserRoles 2, Users 2. Gerçek DB'de FK'ler enabled/trusted, UNIQUE kısıtı unique, CHECK enabled/trusted.

## Bilinen sınır

Durum adları için bu depoda resmi bir Aşama 05 durum sözlüğü bulunmuyor. `Registered`, `Cancelled`, `Attended` değerleri mevcut SQL tasarımında kullanılan katılımcı taslağından taşındı ve DB constraint ile sabitlendi. Yeni bir gereksinim kaynağı daha dar bir durum makinesi tanımlarsa migration ayrı bir geriye uyumlu değişiklikle güncellenmelidir.

## Son regresyon — 2026-11-27

- Canlı `database/tests/05_verify_event_participants.sql` yeniden çalıştırıldı: geçerli insert/default status, FK, UNIQUE duplicate, farklı kullanıcı, CHECK, schema metadata ve migration idempotency dahil **7/7 PASS**; betik transaction rollback yaptı.
- Flask API/katılımcı birim paketi `test_participants.py`: **7/7 PASS**. Yeni test ODBC hata metni kodlamasını doğrular.
- Kısıtlı `SocietasAppLogin` SQL hesabıyla browser E2E'de A06 tagged event'e katılımcı eklendi; ikinci tıklama 409 döndürdü, bir tek kayıt kaldı. Türkçe duplicate hata metni düzeltmeden sonra doğru görüntülendi. Sadece etiketli kullanıcı/event katılımcı satırı cleanup öncesi ayrıca silindi.
- DB app login'e gerekli kolon SELECT ve `usp_EventParticipant_Register/SetStatus` EXECUTE yetkileri verildi; tabloya doğrudan DML verilmedi. İzin testi [güvenlik raporunda](VERITABANI_UYGULAMA_HESABI_GUVENLIK.md).

## Toplu A06/A08 kapanışındaki A05 regresyonu — 2026-11-27

- `tests/test_participants.py`: tekrar **7/7 PASS**.
- `database/tests/05_verify_event_participants.sql`: canlı LocalDB üzerinde tekrar **7/7 PASS**; test satırları transaction rollback ile silindi.
- A07 canlı suite'i de participant insert/status, duplicate, capacity ve overlap kurallarını kapsayan **9/9 PASS** verdi.
- Son cleanup sonrası `EventParticipants=0`; mevcut kullanıcı, kulüp ve etkinlik temel sayımları sırasıyla 2, 1 ve 7 kaldı.
- A05 DB erişimi 5057 Flask testinde `SocietasAppLogin`/`SocietasAppRole` principal'ıyla yürütüldü; uygulama hesabı kontrolleri [güvenlik raporunda](VERITABANI_UYGULAMA_HESABI_GUVENLIK.md).
