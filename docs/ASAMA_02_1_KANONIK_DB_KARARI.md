# SOCIETAS — Aşama 2.1: Kanonik Veritabanı Seçimi ve Parite Analizi

**Tarih:** 12.12.2026 (Europe/Istanbul)  
**Kapsam:** Salt okunur kaynak, yapılandırma, katalog ve satır sayımı. SQL kaynak dosyaları çalıştırılmadı.  
**Karar:** **KARAR İÇİN EK KANIT GEREKLİ**

## Yönetici özeti

- Repo kurulum/README varsayılanı `Societas`; etkin `.env` ve çalışan Flask `web` bağlantısı `Societas_Import` kullanıyor.
- Aynı `db` örneğinde ikisi de ONLINE, compatibility 170 ve collation aynı. İki DB'de aynı 28 uygulama tablosu var; `Societas` ayrıca SQL diagram aracının `sysdiagrams` tablosunu içeriyor.
- Ortak uygulama tablolarının kolon metadata'sı (ad, tür, uzunluk/precision/scale, nullability, identity/computed ve default/computed ifadeleri) karşılaştırmasında fark çıkmadı. FK/check/default ve PK/unique anahtar eşlemeleri aynı. `Societas_Import`'ta üç ek ikincil index var.
- Nesne kapsamı eşdeğer değil: `Import`'ta 25 ek procedure ve 4 view bulunuyor; 9 procedure ve 3 view `RETURN 0`/tek kolon placeholder'ı. `Societas`'taki `usp_Club_List` parametre imzası farklı. Ortak 56 procedure, 32 trigger ve 2 function'ın ham tanım SHA-256 değerleri farklı; aynı davranış oldukları kanıtlanmadı.
- Satırlar farklı. `Societas` / `Societas_Import`: AuditLogs 29/2, ResourceAllocationAudit 701/559, AuditSigningKeys 1/0, ClubBudgets 1/0; Users 2/3, UserRoles 2/3. Değerler rapora alınmadı.
- `SocietasAppLogin`, `Import` içinde hem `SocietasAppRole` hem `db_owner` üyesi. `Societas` içinde `db_owner` üyesi değil. `Import` yetkisi least-privilege belgeleriyle çelişiyor.

Belgeler `Societas` lehine, çalışan bağlantı `Societas_Import` lehine kanıt veriyor. `Import` daha geniş nesne kapsamasına sahip; fakat placeholder'ları ve geniş yetkisi var. İki DB'nin verileri ayrışmış. Kayıtların iş sahibi/soy ağacı kanıtı olmadan birini seçmek veri kaybı ve uygulama uyumsuzluğu riski taşır.

## 1. Kullanılan kanıtlar

| Kaynak | Gözlem |
|---|---|
| `compose.yaml` | `web` → `SERVER=db,1433`; `DATABASE=${DB_NAME:-Societas}`; ODBC 18 `Encrypt=yes;TrustServerCertificate=no`. |
| `.env.example` | `DB_NAME=Societas`. |
| Etkin `.env` | Yalnız `DB_NAME` okundu: `Societas_Import`; sırlar okunup raporlanmadı. |
| `app/repositories/participants.py` | Backend `SOCIETAS_DB_CONNECTION` ortamını kullanıyor; kodda sabit DB adı yok. |
| Canlı `web` | Güvenli şekilde ayıklanmış DSN `db,1433` / `Societas_Import`; gerçek sorgu `@@SERVERNAME=791d7003e40e`, `DB_NAME()=Societas_Import`, login `SocietasAppLogin`. |
| `README.md` | Örnek DB adı ve clean setup hedefi `Societas`; mevcut DB varsa fresh setup duruyor. |
| `database/create_database.sql`, `scripts/setup_database.ps1` | `Societas` oluşturuyor/hedefliyor; setup mevcut DB'yi yükseltmiyor. |
| `scripts/migrate_live_core_backend.ps1`, `database/migrations/20261208_*` | Guard/hedef `Societas`; `Societas_Import` için onaylı migration yolu yok. Çalıştırılmadı. |
| `docs/DOCKER_SETUP.md`, `docs/CORE_BACKEND_ROOT_CAUSE.md` | Önceki restore ve core şema belgeleri `Societas` adını kullanıyor. |
| `docs/ASAMA_02_VERITABANI_ENVANTERI.md` | Etkin web hedefini `Societas_Import` ve kaynak/veri farklarını kaydediyor. |
| Canlı SQL katalogları | Her ikisi ONLINE, compatibility 170, aynı collation. `Societas` create_date 2026-11-28; `Societas_Import` 2026-12-12. Yeni tarih tek başına kanonik olma kanıtı değil. |

## 2. DB karşılaştırması

| Ölçüt | Societas | Societas_Import | Sonuç |
|---|---|---|---|
| SQL örneği/durum | `db`, ONLINE | `db`, ONLINE | Aynı örnek, ayrı DB |
| Compatibility/collation | 170 / SQL_Latin1_General_CP1_CI_AS | 170 / SQL_Latin1_General_CP1_CI_AS | Eşit |
| Etkin web hedefi | Hayır | Evet | Runtime Import'a gidiyor |
| Repo onboarding/kurulum hedefi | Evet | Hayır | Kaynak belgeler Societas diyor |
| Uygulama tabloları | 28 | 28 | Aynı tablo kümesi; Societas ayrıca `sysdiagrams` |
| PK / unique (uygulama tabloları) | 28 / 12 | 28 / 12 | Key kolon eşlemeleri aynı; otomatik isimler farklı olabilir |
| FK / check / default | 49 / 38 / 50 | 49 / 38 / 50 | Tanım/eşleme aynı; FK/check etkin ve trusted |
| İkincil index | 58 | 61 | Import'ta 3 ekstra index |
| Stored procedure | 56 uygulama + 7 diagram aracı | 81 uygulama | Import kapsamı daha geniş; 9 placeholder |
| Trigger | 32, hepsi etkin | 32, hepsi etkin | Aynı isim kümesi, tanım hash'leri farklı |
| View | 0 | 4 | Import'ta 1 tam, 3 placeholder |
| Function | 2 uygulama + `fn_diagramobjects` | 2 uygulama | Ortak iki function tanım hash'i farklı |
| App principal | Role üyesi; `db_owner` değil | Role ve `db_owner` üyesi | Import aşırı yetkili |

### Kolon ve constraint paritesi

İki DB'deki 28 uygulama tablosu için kolon adı, SQL türü, max length, precision, scale, nullability, identity/computed ve default/computed ifadeleri karşılaştırıldı; fark çıkmadı. Bu, kaynak SQL ile eşitlik anlamına gelmez: iki DB'de de legacy `EventTypes.TypeName`, `Equipment.TotalQuantity` ve `Events.SubmittedAt` biçimi bulunuyor.

Check/default tanımları ve FK kolon/ref eşlemeleri iki DB arasında eşleşti. FK/check nesnelerinin tamamı etkin ve trusted. PK/unique count farkı ham katalogda `sysdiagrams` içindir; uygulama tablolarındaki key kolon eşlemeleri eşit.

Import'ta Societas'ta olmayan ikincil index'ler:

- `EquipmentAllocations`: `EquipmentID`, `AllocationStatus`, `EventID`; `Quantity` include.
- `Events`: `ClubID`, `StartDateTime`, `Status`; `EndDateTime`, `Title`, `ExpectedParticipants` include.
- `HallAllocations`: `HallID`, `AllocationStatus`, `EventID`.

### SQL modülleri

**Procedure:** `Societas`'ın 63 procedure sayısının 7'si SQL diagram yardımcılarıdır; 56 uygulama procedure'ü `Import` ile ortaktır. Ortak 56'nın 55'inde parametre adı/türü/uzunluğu/precision/scale/output imzası aynı. Tek fark `usp_Club_List`: Societas `@IncludeInactive bit`, Import `@ActorUserID int` bekliyor.

`Societas_Import`'ta yalnız bulunan 25 procedure:

`usp_Club_Save`, `usp_Club_UserCandidates`, `usp_Club_Users`, `usp_ClubMembership_Save`, `usp_Equipment_List`, `usp_Equipment_Save`, `usp_EquipmentAllocation_Release`, `usp_EquipmentAllocation_Save`, `usp_Event_Cancel`, `usp_Event_List`, `usp_Event_SaveDraft`, `usp_Event_Submit`, `usp_EventParticipant_List`, `usp_EventType_List`, `usp_EventType_Save`, `usp_Hall_List`, `usp_Hall_Save`, `usp_HallAllocation_List`, `usp_HallAllocation_Release`, `usp_Report_AssertActor`, `usp_Report_BudgetExpenses`, `usp_Report_ClubEvents`, `usp_Report_EquipmentUsage`, `usp_Report_HallUsage`, `usp_Resource_AllocateHall`.

Dokuz canlı tanım `AS RETURN 0` placeholder'ı: `usp_Equipment_List`, `usp_Equipment_Save`, `usp_EquipmentAllocation_Save`, `usp_Event_List`, `usp_EventType_List`, `usp_EventType_Save`, `usp_Report_ClubEvents`, `usp_Report_EquipmentUsage`, `usp_Report_HallUsage`.

`Societas`'a özgü yedi procedure (`sp_alterdiagram`, `sp_creatediagram`, `sp_dropdiagram`, `sp_helpdiagramdefinition`, `sp_helpdiagrams`, `sp_renamediagram`, `sp_upgraddiagrams`) ve `fn_diagramobjects`, diagram aracına aittir.

**Trigger:** İki DB'de 32 aynı adlı trigger var, hepsi etkin. Ortak 32 trigger'ın ham `sys.sql_modules.definition` SHA-256'ı farklı çıktı.

**View:** Societas'ta view yok. Import'taki view'lar:

- `vw_ReportBudgetExpenses`: tam rapor view'ı.
- `vw_ReportClubEvents`: yalnız `SELECT ClubID FROM dbo.Clubs` placeholder'ı.
- `vw_ReportEquipmentUsage`: yalnız `SELECT EquipmentID FROM dbo.Equipment` placeholder'ı.
- `vw_ReportHallUsage`: yalnız `SELECT HallAllocationID FROM dbo.HallAllocations` placeholder'ı.

**Function:** Ortak uygulama function'ları `fn_AuditHmacSha256` ve `fn_ClubAvailableBudget`; her ikisinin ham tanım hash'i farklı. Import'ta function eksikliği yok; gövde paritesi ispatlanmış değil.

Ortak 56 procedure, 32 trigger ve 2 function için ham module definition SHA-256 değerleri iki DB arasında farklı. Ham hash; header/whitespace farkını gövdedeki mantık farkından ayırmaz. Bu nedenle exact metinler eşit değil, ancak hash farkının tek başına iş kuralı farkı olduğu iddia edilmiyor. Normalize edilmiş tam gövde diff'i **DOĞRULANAMADI**.

## 3. Tam kayıt sayıları ve veri karşılaştırması

`COUNT_BIG(*)` her tabloda iki DB açıkça seçilerek çalıştırıldı. `sysdiagrams` uygulama tablosu olmadığından dışarıda bırakıldı.

| Tablo | Societas | Societas_Import | Kayıt farkı |
|---|---:|---:|---:|
| AuditLogs | 29 | 2 | Societas +27 |
| AuditSigningKeys | 1 | 0 | Societas +1 |
| ClubBudgets | 1 | 0 | Societas +1 |
| ClubDecisions | 0 | 0 | Eşit, boş |
| ClubDocuments | 0 | 0 | Eşit, boş |
| ClubMemberships | 1 | 1 | Eşit |
| Clubs | 1 | 1 | Eşit |
| ClubTasks | 0 | 0 | Eşit, boş |
| CollaborationClubs | 0 | 0 | Eşit, boş |
| Collaborations | 0 | 0 | Eşit, boş |
| CollaborationTasks | 0 | 0 | Eşit, boş |
| Equipment | 2 | 2 | Eşit |
| EquipmentAllocations | 3 | 3 | Eşit |
| EventParticipants | 0 | 0 | Eşit, boş |
| Events | 7 | 7 | Eşit |
| EventTypes | 3 | 3 | Eşit |
| ExpenseRequests | 0 | 0 | Eşit, boş |
| HallAllocations | 2 | 2 | Eşit |
| Halls | 2 | 2 | Eşit |
| HandoverDecisions | 0 | 0 | Eşit, boş |
| HandoverDocuments | 0 | 0 | Eşit, boş |
| HandoverTasks | 0 | 0 | Eşit, boş |
| ManagementHandovers | 0 | 0 | Eşit, boş |
| Payments | 0 | 0 | Eşit, boş |
| ResourceAllocationAudit | 701 | 559 | Societas +142 |
| Roles | 3 | 3 | Eşit |
| UserRoles | 2 | 3 | Import +1 |
| Users | 2 | 3 | Import +1 |

Hassas satır değerleri göstermeden, her tablonun PK sıralı JSON satır çıktısı SQL Server içinde SHA-256 ile karşılaştırıldı; digest raporlanmadı. Dolu tablolardan `Events`, `Halls`, `Equipment`, `EquipmentAllocations`, `HallAllocations`, `Roles`, `Clubs`, `ClubMemberships`, `EventTypes` içerik bakımından eşleşti. Her iki DB'de boş olan 13 tabloda satır bulunmuyor. İçerik parmak izi farklı altı tablo: `AuditLogs`, `AuditSigningKeys`, `ClubBudgets`, `ResourceAllocationAudit`, `Users`, `UserRoles`. User/email gibi değerler rapora aktarılmadı.

## 4. Bağlantı, yetki ve hedef değişikliğinin etkisi

- Çalışan web DSN'si `db,1433 / Societas_Import`; canlı sorgu da `DB_NAME()=Societas_Import` döndürüyor.
- Hedefi Societas yaparsak uygulama görünümü 3 Import kullanıcısı yerine 2 Societas kullanıcısına; 3 yerine 2 UserRoles'a, 2 yerine 29 AuditLogs'a, 559 yerine 701 ResourceAllocationAudit satırına geçer; ayrıca Societas'ta bir signing key ve bir budget kaydı vardır. Öte yandan Import'a özgü kullanıcı/rol satırları Societas'ta görünmez.
- Veritabanları silinmez; fakat uygulama başka kayıt kümesine bağlanır. Her iki taraftaki sonraki yazılar da ayrışmayı büyütür. Geçiş/merge olmadan hedef değiştirmek uygulama açısından veri kaybı/eksik kayıt etkisi doğurur.
- Her iki DB'de `SocietasAppLogin` ve `SocietasAppRole` var; login her ikisinde role üyesi. Societas'ta `db_owner` değil, Import'ta `db_owner` üyesi.
- App role üzerinde sayılan grant'lar: Societas 37 EXECUTE ve 11 SELECT; Import 15 EXECUTE ve 11 SELECT. `db_owner` üyeliği nedeniyle Import'taki 15 EXECUTE sayısı etkin yetki sınırını tarif etmez.

## 5. Karar kriterleri

| Kriter | Societas | Societas_Import |
|---|---|---|
| Repo belgeleriyle uyum | Güçlü: `.env.example`, README, setup/create SQL, migration guard'ları | Zayıf: repo kurulum varsayılanı değil; sadece etkin `.env` seçiyor |
| Bağlantı yapılandırmasıyla uyum | Hedef değişikliği gerekir | Güçlü: çalışan web buraya bağlı |
| Şema bütünlüğü | Kolon/constraint bütünlüğü iyi; iki DB'de aynı legacy core biçimi | Aynı kolon/constraint durumu; 3 ek index |
| İş nesneleri | Daha az app procedure, view yok; `usp_Club_List` eski imza | Daha geniş nesne seti, ancak 9 procedure ve 3 view placeholder |
| Yetki | `db_owner` yok | App login `db_owner`; least-privilege riski |
| Örnek veri | Eşikler eksik; audit/budget/key tarafında daha çok kayıt | Eşikler eksik; user/user-role tarafında daha çok kayıt |
| Veri/geçiş riski | Import'a özgü user ve UserRoles içerikleri burada görünmez | Societas'a özgü audit, resource audit, key ve budget içerikleri burada görünmez |

## 6. Karar: **KARAR İÇİN EK KANIT GEREKLİ**

Repo'nun resmî kurulum varsayılanı `Societas`, fakat fiilen çalışan uygulama `Societas_Import` kullanıyor. `Import`'ta daha geniş SQL nesnesi kapsamı bulunması tek başına seçim için yeterli değil; içindeki placeholder'lar ve `db_owner` üyeliği önemli eksiler. `Societas` dokümanlarla uyumlu ve daha dar yetkili; ancak eski procedure imzası ve eksik view/nesne kapsamı nedeniyle çalışan uygulama için doğrudan hazır olduğu kanıtlanmıyor.

İki DB'de farklı ve hassas iş kayıtları bulunduğundan, birini seçmek veya diğerine merge/taşıma kararı vermek için kanıt eksik. Bu nedenle seçeneklerden kesin veritabanı adı seçmiyorum. Sahip/DBA'dan şu onaylar ve kanıtlar gerekir:

1. `Societas_Import` hangi backup/import kaynağından üretildi ve geçici mi kalıcı mı?
2. Hangi DB'deki users, roles, audit geçmişi, signing key ve budget kayıtları iş açısından otoritatif?
3. `SocietasAppLogin`'in Import'taki `db_owner` üyeliği kasıtlı mı; kabul edilen yetki modeli ne?
4. Uygulamanın A03/A11 dahil kabul edilen endpoint/procedure/view sürümü hangisi?

## 7. Sonraki güvenli geçiş/parite planı (uygulanmadı)

1. Proje sahibi/DBA kanonik hedefi ve Import DB'nin soy ağacını yazılı olarak onaylar.
2. Her iki DB'nin ayrı `COPY_ONLY, CHECKSUM` backup/restore-verify planı hazırlanır; orijinal DB'lerde migration/write yapılmaz.
3. Yedek kopyalarda normalize edilmiş tam module diff'i; ortak procedure/trigger/function gövdeleri; view bağımlılıkları; index filtre/kolonları; PK/UQ/FK/check/default tanımları karşılaştırılır.
4. Veri eşleme ve merge planı hazırlanır: user identity/email çakışmaları, UserRoles, audit kayıt zinciri/imza anahtarı, budgets ve resource-audit bütünlüğü; hassas değerler raporlanmadan checksum/count ile denetlenir.
5. Ayrı disposable clone'da seçilen hedef için gerekli migration, procedure/view paritesi, least-privilege izinleri ve uygulama endpoint sözleşmesi doğrulanır. `db_owner` kararı ayrıca ele alınır.
6. Yedek, mapping, rollback ve kabul planı onaylanmadan uygulama bağlantı hedefi değiştirilmez; bundan sonra ayrı bir geçiş görevi açılır. Aşama 3'e geçilmedi.

## 8. Yöntem ve değişiklik kaydı

- Önce mevcut Aşama 2 raporu, compose, `.env.example`, `.env` içindeki yalnız `DB_NAME`, backend connection factory, README, setup/migration dosyaları ve Docker/root-cause belgeleri okundu. Bu rapor önce mevcut değildi; yeni oluşturuldu.
- `docker compose ps`, `sys.databases`, iki DB'nin `sys.tables`, `sys.columns`, `sys.types`, constraints, `sys.indexes`, `sys.objects`, `sys.sql_modules`, `sys.parameters`, principals/roles/permissions katalogları salt okunur sorgulandı.
- Her uygulama tablosu için iki DB'de `COUNT_BIG(*)`; hassas satırlar gösterilmeden PK sıralı JSON SHA-256 karşılaştırması yapıldı.
- Ham `sys.sql_modules.definition` hash'leri karşılaştırıldı. Bu karşılaştırma byte/text eşitliğini sınar; header/whitespace farkını semantik gövde farkından ayırmaz. Tam normalize edilmiş bütün module diff'i bu raporda **DOĞRULANAMADI**.
- SQL kaynakları, migration, seed, DDL, DML, fixture, canlı iş kuralı testi, servis recreate, volume işlemi veya bağlantı ayarı değişikliği çalıştırılmadı.
