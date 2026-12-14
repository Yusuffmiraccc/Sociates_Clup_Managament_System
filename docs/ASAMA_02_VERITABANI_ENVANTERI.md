# SOCIETAS — Aşama 2 Canlı Veritabanı Envanteri ve TLS Raporu

**Tarih:** 12.12.2026 (Europe/Istanbul)  
**Yöntem:** Canlı web konteynerinin uygulama DB bağlantısı ve SQL Server katalogları; bütün SQL sorguları salt okunur `SELECT` sorgularıdır.  
**Sonuç:** Canlı hedef ve kapsamlı nesne envanteri belirlendi. Kritik fark: etkin veritabanı adı `Societas_Import` (kaynak `.env` ile uyumlu); eski rapor/README'deki `Societas` adına göre güncel hedef varsayılmamalı.

## A. Genel durum

- Doğru uygulama örneği: Compose `db` servisi, konteyner `sociatesclupmanagamentsystem-db-1`, SQL Server 2025 Express `17.0.5065.9`; uygulama login'i `SocietasAppLogin`.
- Uygulamanın canlı sorgusu `@@SERVERNAME=791d7003e40e`, `DB_NAME()=Societas_Import`; `SELECT 1 AS ConnectionTest` sonucu `1`.
- SQL Server oturumu şifreli: ayrı yönetici oturumunda `encrypt_option=TRUE`, `auth_scheme=SQL`. App login'in DMV sorgusu `VIEW SERVER PERFORMANCE STATE` yetkisi olmadığından reddedildi.
- Compose bağlantı kaynağı ODBC Driver 18, `Encrypt=yes;TrustServerCertificate=no` gösteriyor. Web konteynerinden aynı yapılandırılmış app bağlantısıyla `SELECT 1` geçti; bu yapılandırmada sunucu sertifikası doğrulaması atlanmıyor ve oturum kurulabildi. Sunucu sertifikasının dosya/PKI zinciri ayrıntıları ayrıca katalogdan doğrulanmadı.
- Canlı nesne görünürlüğü uygulama principal'ı ile sorgulandı. Katalog görünürlüğü oturumun izinleriyle sınırlı olabilir; aşağıdaki sayılar bu erişilebilir metadata kapsamındadır.

## B. Docker ve bağlantı

| Compose servisi | Konteyner | Image/durum | Host portu | Rol/hedef |
|---|---|---|---|---|
| `web` | `sociatesclupmanagamentsystem-web-1` | Uygulama image, healthy | `127.0.0.1:8080→5057` | SQL istemcisi |
| `db` | `sociatesclupmanagamentsystem-db-1` | SQL Server 2025 Express, healthy | `127.0.0.1:14335→1433` | Uygulama SQL örneği; `Societas_Import` |
| `a07-db` | `sociatesclupmanagamentsystem-a07-db-1` | SQL Server 2025, healthy | `127.0.0.1:14336→1433` | Ayrı A07 test SQL örneği; uygulama hedefi değil |

Compose `web` bağlantısı `SERVER=db,1433` ve `DATABASE=${DB_NAME:-Societas}` kuruyor. Bu checkout'un `.env` dosyasındaki etkin `DB_NAME=Societas_Import`; canlı `DB_NAME()` bunu doğruladı. `.env` sırları bu rapora alınmadı. Önceki Aşama 1/15 raporlarında `Societas` için yazılmış sonuçlar tarihsel kanıttır ve bugünkü `Societas_Import` hedefiyle karıştırılmamalıdır.

## C. Canlı nesne sayıları

| Nesne | Sayı | Ek bilgi |
|---|---:|---|
| Kullanıcı tablosu | 28 | Hepsi görünür `dbo` şemasında |
| Stored procedure | 81 | Parametre adları/türleri katalogda görünür; tanımların çoğu erişilebilir |
| Trigger | 32 | Tablo trigger'ları; kaynakta audit trigger'ları dinamik üretiliyor |
| View | 4 | Tanımları erişilebilir |
| Function | 2 | İkisi de scalar; tanım görünür |
| PK / unique / FK / check / default | 28 / 12 / 49 / 38 / 50 | `dbo` tablo ilişkileri dahil |
| Index | 61 | Kullanıcı tablolarında, index ID > 0 |
| Sequence / kullanıcı tanımlı tip | 0 / 0 | Görünen katalog sonucu |

Foreign key'lerin 49'u adları ve referanslanan tablo ilişkileriyle listelendi; hepsi etkin (`is_disabled=0`). Stored procedure'lerde parametre metadata'sı bulundu. Dört view ve iki function tanım bayrağı görünür. Trigger'lar `AFTER`/`INSTEAD OF` ve devre dışı durumu ile katalogda listelendi; metadata içindeki 32 trigger'ın tamamı etkin. Constraint ve index tam isim/kolon detayları canlı sorgularda incelendi.

## D. Tablolar ve kayıt durumu

Sınıflandırma: tanım/master = Users, Roles, Clubs, EventTypes, Halls, Equipment; operasyonel = üyelik, etkinlik, tahsis, finans, işbirliği, hafıza ve audit kayıtları. `AuditSigningKeys` yapılandırma/audit destek tablosu olarak ayrı tutuldu. Gereksinim: tanım/master için 10; operasyonel için 30. Bu sınıflandırma görev bağlamına göre yaklaşık olup sınır vakalar belirtilmiştir.

| Tablo | Sınıf | Kayıt | Min. | Durum |
|---|---|---:|---:|---|
| AuditLogs | Operasyonel/audit | 2 | 30 | Yetersiz |
| AuditSigningKeys | Sistem yapılandırması | 0 | — | Sınıflandırma bekliyor |
| ClubBudgets | Operasyonel | 0 | 30 | Yetersiz |
| ClubDecisions | Operasyonel | 0 | 30 | Yetersiz |
| ClubDocuments | Operasyonel | 0 | 30 | Yetersiz |
| ClubMemberships | Operasyonel ilişki | 1 | 30 | Yetersiz |
| Clubs | Master | 1 | 10 | Yetersiz |
| ClubTasks | Operasyonel | 0 | 30 | Yetersiz |
| CollaborationClubs | Operasyonel ilişki | 0 | 30 | Yetersiz |
| Collaborations | Operasyonel | 0 | 30 | Yetersiz |
| CollaborationTasks | Operasyonel | 0 | 30 | Yetersiz |
| Equipment | Tanım | 2 | 10 | Yetersiz |
| EquipmentAllocations | Operasyonel | 3 | 30 | Yetersiz |
| EventParticipants | Operasyonel | 0 | 30 | Yetersiz |
| Events | Operasyonel | 7 | 30 | Yetersiz |
| EventTypes | Tanım | 3 | 10 | Yetersiz |
| ExpenseRequests | Operasyonel | 0 | 30 | Yetersiz |
| HallAllocations | Operasyonel | 2 | 30 | Yetersiz |
| Halls | Tanım | 2 | 10 | Yetersiz |
| HandoverDecisions | Operasyonel ilişki | 0 | 30 | Yetersiz |
| HandoverDocuments | Operasyonel ilişki | 0 | 30 | Yetersiz |
| HandoverTasks | Operasyonel ilişki | 0 | 30 | Yetersiz |
| ManagementHandovers | Operasyonel | 0 | 30 | Yetersiz |
| Payments | Operasyonel | 0 | 30 | Yetersiz |
| ResourceAllocationAudit | Operasyonel/audit | 559 | 30 | Yeterli |
| Roles | Tanım | 3 | 10 | Yetersiz |
| UserRoles | Operasyonel ilişki | 3 | 30 | Yetersiz |
| Users | Master | 3 | 10 | Yetersiz |

Satır sayıları `sys.partitions.rows` üzerinden hesaplanan gerçek partition row metadata'sıdır; tablo içeriği okunmadı. Bu kontrolde hiçbir fixture eklenmedi.

## E. Kaynak kod ve canlı şema karşılaştırması

- SQL tanım kaynakları `database/schema/`, `database/seed/` ve migration dosyalarında. Canlıdaki 28 tablo, 81 procedure, 32 trigger, 4 view ve 2 function türlerinin kaynak DDL karşılıkları bulundu; tanım nesnelerinin ana adları kaynakla uyumlu görünüyor.
- Beş odak tablosu canlıda mevcut ve kaynakta tanımlı: `Users` (3), `Roles` (3), `UserRoles` (3), `Clubs` (1), `ClubMemberships` (1). `Clubs` ve `ClubMemberships` yeniden oluşturulmadı.
- Nesne tanımlarının byte/hash veya normalize edilmiş tam AST karşılaştırması yapılmadı. Özellikle migration'lar ve dinamik audit trigger üretimi nedeniyle tanım düzeyindeki fark durumu **doğrulanamadı**; isim varlığı, tanımların eşit olduğunu kanıtlamaz.
- Canlıda yalnızca var olup kaynakta olmayan kullanıcı nesnesi tespit edilmedi. Sistem şeması nesneleri bu karşılaştırma kapsamına dahil değil.
- Uygulama hedef DB adı güncel `.env` ile uyumludur; `Societas` adına dayanan önceki kayıtlarla isim farkı tarihsel/konfigürasyon sapmasıdır.

## F. TLS ve güvenlik

- Compose app DSN: ODBC Driver 18, `Encrypt=yes`, `TrustServerCertificate=no`; parola raporlanmadı.
- App connection üzerinden `SELECT 1` başarılı; `TrustServerCertificate=no` ile çalışan uygulama bağlantısı TLS sertifika doğrulamasını atlamaz. Bu oturumda bağlantı kabul edildiği için istemci doğrulama zinciri bağlantı açısından başarılıdır.
- SQL Server DMV yönetici oturumunda `encrypt_option=TRUE`, `auth_scheme=SQL`; bu yönetici oturumunun şifreli olduğunu kanıtlar. App login DMV sorgusu izin hatasıyla engellendi, dolayısıyla app oturumunun DMV'den doğrudan ölçümü **BLOCKED**.
- Sertifikanın thumbprint, SAN/hostname, issuer ve geçerlilik tarihleri bu incelemede okunmadı. Önceki Aşama 15 raporlarında self-signed hata ve `TrustServerCertificate=yes` ile başarılı oturum gibi çelişkili tarihsel gözlemler bulunuyor; güncel Compose `no` ve güncel app SQL bağlantısı başarılı. Geçmiş kayıtlar bugünkü durum yerine kullanılamaz.
- Öneri: sunucu sertifika/CA zincirini ve `db` SAN/hostname eşleşmesini yönetici tarafından ayrı sertifika metadata kontrolüyle belgeleyin; `TrustServerCertificate=no` ayarını koruyun.

## G. Sorunlar ve sonraki adımlar

| Önem | Kanıt | Olası etki | Öneri |
|---|---|---|---|
| Yüksek | 28 tablodan yalnız `ResourceAllocationAudit` (559) en az 30; tüm diğer operasyon tabloları 0–7. Tanım/master tabloları 1–3 kayıt. | Ödevin örnek veri eşikleri karşılanmıyor. | Aşama 3'te hedefli ve sentetik seed planla; canlıya uygulama öncesi kullanıcı onayı/ayrı test DB değerlendirmesi yap. |
| Orta | `Societas_Import` canlı DB hedefi; eski belgelerde `Societas` adı. | Yanlış DB'ye bağlanma/raporlama riski. | README, rapor ve ortam örneklerini etkin geliştirme hedefiyle tutarlılaştır; veritabanı değiştirmeden önce açık hedef guard ekle. |
| Orta | App login DMV sorgusunda `VIEW SERVER PERFORMANCE STATE` eksik. | App oturumunun encrypt DMV kanıtı alınamadı. | En az yetkiyi koruyarak DBA oturumuyla oturum DMV'si al; app login'e geniş sunucu izni verme. |
| Düşük | Sertifika metadata'sı ve tam kaynak/live definition diff bu turda çıkarılmadı. | Katalog envanteri var; tanım eşitliği ve PKI ayrıntısı eksik. | Salt okunur karşılaştırma ve sertifika envanterini ayrı teknik kontrol olarak tamamla. |

## H. Aşama 2 kabul kriterleri

| # | Ölçüt | Sonuç | Kanıt |
|---:|---|---|---|
| 1 | Doğru SQL Server örneği belirlendi | PASS | Compose `db`, canlı server adı ve web bağlantısı; `a07-db` ayrıldı. |
| 2 | Doğru DB hedefi doğrulandı | PASS | App principal `DB_NAME()=Societas_Import`, `.env` ile eşleşiyor. |
| 3 | `SELECT 1` çalıştı | PASS | App bağlantısı sonucu 1. |
| 4 | SQL Server sürümü belirlendi | PASS | SQL Server 2025 RTM-CU11, `17.0.5065.9`. |
| 5 | Tablolar ve ilişkiler listelendi | PASS | 28 tablo, 49 FK ve constraint sayımları. |
| 6 | Stored procedure listelendi | PASS | 81 procedure; parametre metadata'sı sorgulandı. |
| 7 | Trigger listelendi | PASS | 32 tablo trigger'ı ve etkinlik durumu. |
| 8 | View listelendi | PASS | 4; tanımlar erişilebilir. |
| 9 | Function listelendi | PASS | 2 scalar function; tanımlar erişilebilir. |
| 10 | Kaynak/live karşılaştırma | BLOCKED | İsim seviyesinde uyum; tam definition karşılaştırması tamamlanmadı. |
| 11 | Örnek veri gereksinimleri değerlendirildi | PASS | 28 tablo row count ve eşik durumu raporlandı. |
| 12 | TLS ve sertifika değerlendirmesi | BLOCKED | Şifreleme ve `TrustServerCertificate=no` kanıtlandı; app DMV yetkisi ve sertifika metadata ayrıntısı eksik. |
| 13 | Şema/veri değişmedi | PASS | Yalnız SELECT/katalog sorguları; DML/DDL, migration, seed veya container/volume değişikliği yok. |

**Karar:** Aşama 2 incelemesi tamamlandı; Aşama 2 kabulü henüz tamamlandı sayılamaz. Tam şema tanımı karşılaştırması ve uygulama oturumu/sertifika metadata kanıtı eksik, örnek veri gereksinimleri karşılanmıyor.

## Çalıştırılan kontroller ve sorgular

- `docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"`
- Compose, `.env.example`, README, `app` bağlantı kodu, `database/schema`, `database/seed`, migrations ve önceki Aşama 1/Aşama 15 raporları salt okunur incelendi.
- Uygulama ODBC bağlantısı: `SELECT 1 AS ConnectionTest`; `SELECT @@SERVERNAME, DB_NAME(), @@VERSION`; katalog SELECT'leri `sys.tables`, `sys.partitions`, `sys.objects`, `sys.procedures`, `sys.parameters`, `sys.triggers`, `sys.trigger_events`, `sys.views`, `sys.sql_modules`, `sys.functions` karşılıkları, `sys.foreign_keys`, constraint katalogları, `sys.indexes`, `sys.sequences`, `sys.types`.
- Ayrı yönetici oturumunda salt okunur `SELECT encrypt_option, auth_scheme FROM sys.dm_exec_connections WHERE session_id=@@SPID`.
- App login ile DMV çağrısı izin nedeniyle başarısız oldu; başarı olarak değerlendirilmedi.
- Çalışma ağacında bu rapor dışında hiçbir dosya veya veritabanı değiştirilmedi. Önceden mevcut kullanıcı değişiklikleri korundu.

## Aşama 3 için önerilen işler (önem sırasıyla)

1. Seed öncesi hedef veritabanını açıkça sabitle ve doğrula: `Societas_Import` mı, ayrı disposable test DB mi; seed'in canlı kullanıcı verisine etkisini onayla.
2. Tanım/master tabloları için en az 10, operasyon tabloları için en az 30 sentetik ve ilişkisel tutarlı kayıt tasarla; `AuditSigningKeys` için ayrıca sınıflandırma kararı ver.
3. Gerçek satırları uygulamadan önce test DB'de seed/cleanup ve FK/constraint doğrulama planı hazırla.
4. Kaynak SQL ile canlı DDL'yi tam karşılaştır; eksik/farklı nesneler için yalnız rapor ve kontrollü migration planı üret.
5. DBA ile sertifika issuer/SAN/thumbprint/geçerlilik envanterini kaydet ve app oturumunda TLS DMV kanıtı gerekiyorsa dar kapsamlı güvenli yöntem belirle.


## Ek 1 — Canlı nesne adları ve ilişkiler

### Primary key'ler

| Tablo | PK constraint |
|---|---|
| AuditLogs | PK_AuditLogs |
| AuditSigningKeys | PK_AuditSigningKeys |
| ClubBudgets | PK_ClubBudgets |
| ClubDecisions | PK_ClubDecisions |
| ClubDocuments | PK_ClubDocuments |
| ClubMemberships | PK_ClubMemberships |
| Clubs | PK__Clubs__D35058C71CB311BF |
| ClubTasks | PK_ClubTasks |
| CollaborationClubs | PK_CollaborationClubs |
| Collaborations | PK_Collaborations |
| CollaborationTasks | PK_CollaborationTasks |
| Equipment | PK__Equipmen__344745995F09758F |
| EquipmentAllocations | PK__Equipmen__BA4A23A9430923C2 |
| EventParticipants | PK_EventParticipants |
| Events | PK_Events |
| EventTypes | PK_EventTypes |
| ExpenseRequests | PK_ExpenseRequests |
| HallAllocations | PK__HallAllo__5025420A41ECA5C6 |
| Halls | PK__Halls__7E60E274B4DF5F4E |
| HandoverDecisions | PK_HandoverDecisions |
| HandoverDocuments | PK_HandoverDocuments |
| HandoverTasks | PK_HandoverTasks |
| ManagementHandovers | PK_ManagementHandovers |
| Payments | PK_Payments |
| ResourceAllocationAudit | PK__Resource__A17F23B8FE7BFEB6 |
| Roles | PK__Roles__8AFACE3A21E468D1 |
| UserRoles | PK_UserRoles |
| Users | PK__Users__1788CCAC3512A176 |

### Foreign key ilişkileri

| Tablo | FK | Kolon | Referans | Referans kolonu |
|---|---|---|---|---|
| ClubBudgets | FK_ClubBudgets_Clubs | ClubID | Clubs | ClubID |
| ClubDecisions | FK_ClubDecisions_Club | ClubID | Clubs | ClubID |
| ClubDecisions | FK_ClubDecisions_Document | RelatedDocumentID | ClubDocuments | DocumentID |
| ClubDecisions | FK_ClubDecisions_User | RecordedByUserID | Users | UserID |
| ClubDocuments | FK_ClubDocuments_Club | ClubID | Clubs | ClubID |
| ClubDocuments | FK_ClubDocuments_Uploader | UploadedByUserID | Users | UserID |
| ClubMemberships | FK_ClubMemberships_Clubs | ClubID | Clubs | ClubID |
| ClubMemberships | FK_ClubMemberships_Users | UserID | Users | UserID |
| ClubTasks | FK_ClubTasks_Assignee | AssignedToUserID | Users | UserID |
| ClubTasks | FK_ClubTasks_Club | ClubID | Clubs | ClubID |
| ClubTasks | FK_ClubTasks_Creator | CreatedByUserID | Users | UserID |
| ClubTasks | FK_ClubTasks_Decision | RelatedDecisionID | ClubDecisions | DecisionID |
| ClubTasks | FK_ClubTasks_Document | RelatedDocumentID | ClubDocuments | DocumentID |
| CollaborationClubs | FK_CollaborationClubs_Club | ClubID | Clubs | ClubID |
| CollaborationClubs | FK_CollaborationClubs_Collaboration | CollaborationID | Collaborations | CollaborationID |
| CollaborationClubs | FK_CollaborationClubs_InvitedBy | InvitedByUserID | Users | UserID |
| Collaborations | FK_Collaborations_Club | CreatedByClubID | Clubs | ClubID |
| Collaborations | FK_Collaborations_Event | RelatedEventID | Events | EventID |
| Collaborations | FK_Collaborations_User | CreatedByUserID | Users | UserID |
| CollaborationTasks | FK_CollaborationTasks_CollabClub | AssignedClubID | CollaborationClubs | ClubID |
| CollaborationTasks | FK_CollaborationTasks_CollabClub | CollaborationID | CollaborationClubs | CollaborationID |
| CollaborationTasks | FK_CollaborationTasks_CreatedBy | CreatedByUserID | Users | UserID |
| EquipmentAllocations | FK_EquipmentAllocations_Equipment | EquipmentID | Equipment | EquipmentID |
| EquipmentAllocations | FK_EquipmentAllocations_Events | EventID | Events | EventID |
| EventParticipants | FK_EventParticipants_Events | EventID | Events | EventID |
| EventParticipants | FK_EventParticipants_Users | UserID | Users | UserID |
| Events | FK_Events_Clubs | ClubID | Clubs | ClubID |
| Events | FK_Events_CreatedByUser | CreatedByUserID | Users | UserID |
| Events | FK_Events_EventTypes | EventTypeID | EventTypes | EventTypeID |
| Events | FK_Events_ReviewedByUser | ReviewedByUserID | Users | UserID |
| ExpenseRequests | FK_ExpenseRequests_Budget_Club | ClubBudgetID | ClubBudgets | ClubBudgetID |
| ExpenseRequests | FK_ExpenseRequests_Budget_Club | ClubID | ClubBudgets | ClubID |
| ExpenseRequests | FK_ExpenseRequests_DecidedBy | DecidedByUserID | Users | UserID |
| ExpenseRequests | FK_ExpenseRequests_Event_Club | ClubID | Events | ClubID |
| ExpenseRequests | FK_ExpenseRequests_Event_Club | EventID | Events | EventID |
| ExpenseRequests | FK_ExpenseRequests_RequestedBy | RequestedByUserID | Users | UserID |
| HallAllocations | FK_HallAllocations_Events | EventID | Events | EventID |
| HallAllocations | FK_HallAllocations_Halls | HallID | Halls | HallID |
| HandoverDecisions | FK_HandoverDecisions_D | DecisionID | ClubDecisions | DecisionID |
| HandoverDecisions | FK_HandoverDecisions_H | HandoverID | ManagementHandovers | HandoverID |
| HandoverDocuments | FK_HandoverDocuments_D | DocumentID | ClubDocuments | DocumentID |
| HandoverDocuments | FK_HandoverDocuments_H | HandoverID | ManagementHandovers | HandoverID |
| HandoverTasks | FK_HandoverTasks_H | HandoverID | ManagementHandovers | HandoverID |
| HandoverTasks | FK_HandoverTasks_T | TaskID | ClubTasks | TaskID |
| ManagementHandovers | FK_ManagementHandovers_Club | ClubID | Clubs | ClubID |
| ManagementHandovers | FK_ManagementHandovers_Creator | CreatedByUserID | Users | UserID |
| ManagementHandovers | FK_ManagementHandovers_Incoming | IncomingUserID | Users | UserID |
| ManagementHandovers | FK_ManagementHandovers_Outgoing | OutgoingUserID | Users | UserID |
| Payments | FK_Payments_ExpenseRequests | ExpenseRequestID | ExpenseRequests | ExpenseRequestID |
| Payments | FK_Payments_RecordedBy | RecordedByUserID | Users | UserID |
| UserRoles | FK_UserRoles_Roles | RoleID | Roles | RoleID |
| UserRoles | FK_UserRoles_Users | UserID | Users | UserID |

### Unique, check ve default constraint'ler

| Tablo | Constraint | Tür |
|---|---|---|
| AuditLogs | CK_AuditLogs_Action | CHECK_CONSTRAINT |
| AuditLogs | CK_AuditLogs_ActorKind | CHECK_CONSTRAINT |
| AuditLogs | CK_AuditLogs_ActorShape | CHECK_CONSTRAINT |
| AuditLogs | CK_AuditLogs_ErrorCode | CHECK_CONSTRAINT |
| AuditLogs | CK_AuditLogs_Module | CHECK_CONSTRAINT |
| AuditLogs | CK_AuditLogs_Outcome | CHECK_CONSTRAINT |
| AuditLogs | DF_AuditLogs_OccurredAt | DEFAULT_CONSTRAINT |
| AuditSigningKeys | CK_AuditSigningKeys_KeyLength | CHECK_CONSTRAINT |
| AuditSigningKeys | CK_AuditSigningKeys_Singleton | CHECK_CONSTRAINT |
| AuditSigningKeys | DF_AuditSigningKeys_CreatedAt | DEFAULT_CONSTRAINT |
| ClubBudgets | CK_ClubBudgets_AcademicYear | CHECK_CONSTRAINT |
| ClubBudgets | CK_ClubBudgets_Amount | CHECK_CONSTRAINT |
| ClubBudgets | DF_ClubBudgets_CreatedAt | DEFAULT_CONSTRAINT |
| ClubBudgets | DF_ClubBudgets_UpdatedAt | DEFAULT_CONSTRAINT |
| ClubBudgets | UQ_ClubBudgets_Budget_Club | UNIQUE_CONSTRAINT |
| ClubBudgets | UQ_ClubBudgets_Club_Year | UNIQUE_CONSTRAINT |
| ClubDecisions | DF_ClubDecisions_Archived | DEFAULT_CONSTRAINT |
| ClubDecisions | DF_ClubDecisions_CreatedAt | DEFAULT_CONSTRAINT |
| ClubDocuments | CK_ClubDocuments_Category | CHECK_CONSTRAINT |
| ClubDocuments | CK_ClubDocuments_Size | CHECK_CONSTRAINT |
| ClubDocuments | DF_ClubDocuments_Archived | DEFAULT_CONSTRAINT |
| ClubDocuments | DF_ClubDocuments_CreatedAt | DEFAULT_CONSTRAINT |
| ClubDocuments | DF_ClubDocuments_StorageKey | DEFAULT_CONSTRAINT |
| ClubDocuments | DF_ClubDocuments_UpdatedAt | DEFAULT_CONSTRAINT |
| ClubDocuments | UQ_ClubDocuments_StorageKey | UNIQUE_CONSTRAINT |
| ClubMemberships | CK_ClubMemberships_MembershipType | CHECK_CONSTRAINT |
| ClubMemberships | DF_ClubMemberships_IsActive | DEFAULT_CONSTRAINT |
| ClubMemberships | DF_ClubMemberships_JoinedAt | DEFAULT_CONSTRAINT |
| ClubMemberships | DF_ClubMemberships_MembershipType | DEFAULT_CONSTRAINT |
| Clubs | DF_Clubs_CreatedAt | DEFAULT_CONSTRAINT |
| Clubs | DF_Clubs_IsActive | DEFAULT_CONSTRAINT |
| Clubs | UQ__Clubs__7A58A9CFF3C3FEAC | UNIQUE_CONSTRAINT |
| ClubTasks | CK_ClubTasks_Priority | CHECK_CONSTRAINT |
| ClubTasks | CK_ClubTasks_Status | CHECK_CONSTRAINT |
| ClubTasks | DF_ClubTasks_CreatedAt | DEFAULT_CONSTRAINT |
| ClubTasks | DF_ClubTasks_Priority | DEFAULT_CONSTRAINT |
| ClubTasks | DF_ClubTasks_Status | DEFAULT_CONSTRAINT |
| ClubTasks | DF_ClubTasks_UpdatedAt | DEFAULT_CONSTRAINT |
| CollaborationClubs | CK_CollaborationClubs_Response | CHECK_CONSTRAINT |
| CollaborationClubs | CK_CollaborationClubs_Status | CHECK_CONSTRAINT |
| CollaborationClubs | DF_CollaborationClubs_InvitedAt | DEFAULT_CONSTRAINT |
| Collaborations | CK_Collaborations_Status | CHECK_CONSTRAINT |
| Collaborations | CK_Collaborations_Title | CHECK_CONSTRAINT |
| Collaborations | DF_Collaborations_CreatedAt | DEFAULT_CONSTRAINT |
| Collaborations | DF_Collaborations_Status | DEFAULT_CONSTRAINT |
| Collaborations | DF_Collaborations_UpdatedAt | DEFAULT_CONSTRAINT |
| CollaborationTasks | CK_CollaborationTasks_Status | CHECK_CONSTRAINT |
| CollaborationTasks | CK_CollaborationTasks_Title | CHECK_CONSTRAINT |
| CollaborationTasks | DF_CollaborationTasks_CreatedAt | DEFAULT_CONSTRAINT |
| CollaborationTasks | DF_CollaborationTasks_Status | DEFAULT_CONSTRAINT |
| CollaborationTasks | DF_CollaborationTasks_UpdatedAt | DEFAULT_CONSTRAINT |
| Equipment | CK_Equipment_OutOfServiceQuantity | CHECK_CONSTRAINT |
| Equipment | CK_Equipment_TotalQuantity | CHECK_CONSTRAINT |
| Equipment | DF_Equipment_IsActive | DEFAULT_CONSTRAINT |
| Equipment | DF_Equipment_OutOfServiceQuantity | DEFAULT_CONSTRAINT |
| Equipment | UQ_Equipment_EquipmentName | UNIQUE_CONSTRAINT |
| EquipmentAllocations | CK_EquipmentAllocations_Quantity | CHECK_CONSTRAINT |
| EquipmentAllocations | CK_EquipmentAllocations_Status | CHECK_CONSTRAINT |
| EquipmentAllocations | DF_EquipmentAllocations_AllocatedAt | DEFAULT_CONSTRAINT |
| EquipmentAllocations | DF_EquipmentAllocations_Status | DEFAULT_CONSTRAINT |
| EventParticipants | CK_EventParticipants_Status | CHECK_CONSTRAINT |
| EventParticipants | DF_EventParticipants_CreatedAt | DEFAULT_CONSTRAINT |
| EventParticipants | DF_EventParticipants_Status | DEFAULT_CONSTRAINT |
| EventParticipants | DF_EventParticipants_UpdatedAt | DEFAULT_CONSTRAINT |
| EventParticipants | UQ_EventParticipants_Event_User | UNIQUE_CONSTRAINT |
| Events | CK_Events_DateRange | CHECK_CONSTRAINT |
| Events | CK_Events_ExpectedParticipants | CHECK_CONSTRAINT |
| Events | CK_Events_Status | CHECK_CONSTRAINT |
| Events | DF_Events_CreatedAt | DEFAULT_CONSTRAINT |
| Events | DF_Events_Status | DEFAULT_CONSTRAINT |
| Events | UQ_Events_Event_Club | UNIQUE_CONSTRAINT |
| EventTypes | DF_EventTypes_IsActive | DEFAULT_CONSTRAINT |
| EventTypes | UQ_EventTypes_TypeName | UNIQUE_CONSTRAINT |
| ExpenseRequests | CK_ExpenseRequests_Amount | CHECK_CONSTRAINT |
| ExpenseRequests | CK_ExpenseRequests_Decision | CHECK_CONSTRAINT |
| ExpenseRequests | CK_ExpenseRequests_ExpenseType | CHECK_CONSTRAINT |
| ExpenseRequests | CK_ExpenseRequests_Status | CHECK_CONSTRAINT |
| ExpenseRequests | DF_ExpenseRequests_RequestedAt | DEFAULT_CONSTRAINT |
| ExpenseRequests | DF_ExpenseRequests_Status | DEFAULT_CONSTRAINT |
| HallAllocations | CK_HallAllocations_Status | CHECK_CONSTRAINT |
| HallAllocations | DF_HallAllocations_AllocatedAt | DEFAULT_CONSTRAINT |
| HallAllocations | DF_HallAllocations_Status | DEFAULT_CONSTRAINT |
| Halls | CK_Halls_Capacity | CHECK_CONSTRAINT |
| Halls | DF_Halls_IsActive | DEFAULT_CONSTRAINT |
| Halls | UQ_Halls_HallName | UNIQUE_CONSTRAINT |
| ManagementHandovers | CK_ManagementHandovers_Parties | CHECK_CONSTRAINT |
| ManagementHandovers | CK_ManagementHandovers_Status | CHECK_CONSTRAINT |
| ManagementHandovers | DF_ManagementHandovers_CreatedAt | DEFAULT_CONSTRAINT |
| ManagementHandovers | DF_ManagementHandovers_Status | DEFAULT_CONSTRAINT |
| ManagementHandovers | DF_ManagementHandovers_UpdatedAt | DEFAULT_CONSTRAINT |
| Payments | CK_Payments_Amount | CHECK_CONSTRAINT |
| Payments | DF_Payments_PaidAt | DEFAULT_CONSTRAINT |
| Payments | UQ_Payments_IdempotencyKey | UNIQUE_CONSTRAINT |
| ResourceAllocationAudit | DF_ResourceAllocationAudit_ChangedAt | DEFAULT_CONSTRAINT |
| ResourceAllocationAudit | DF_ResourceAllocationAudit_ChangedBy | DEFAULT_CONSTRAINT |
| Roles | UQ__Roles__8A2B6160E0BCA3AC | UNIQUE_CONSTRAINT |
| UserRoles | DF_UserRoles_AssignedAt | DEFAULT_CONSTRAINT |
| Users | DF_Users_CreatedAt | DEFAULT_CONSTRAINT |
| Users | DF_Users_IsActive | DEFAULT_CONSTRAINT |
| Users | UQ__Users__A9D10534662B06D2 | UNIQUE_CONSTRAINT |

### Stored procedure ve parametre imzaları

| Procedure | Parametreler |
|---|---|
| sp_AllocateEquipment | @EventID int, @EquipmentID int, @Quantity int |
| sp_AllocateHall | @EventID int, @HallID int |
| sp_CancelEvent | @EventID int, @CancelledByUserID int, @CancelReason nvarchar |
| sp_CreateEvent | @ClubID int, @EventTypeID int, @CreatedByUserID int, @Title nvarchar, @Description nvarchar, @StartDateTime datetime2, @EndDateTime datetime2, @ExpectedParticipants int, @NewEventID int OUTPUT |
| sp_GetAvailableResources | @StartDateTime datetime2, @EndDateTime datetime2, @ExpectedParticipants int |
| sp_ReviewEvent | @EventID int, @ReviewedByUserID int, @Decision nvarchar, @ReviewNote nvarchar |
| sp_SubmitEvent | @EventID int, @SubmittedByUserID int |
| usp_A09_CreateDecision | @ClubID int, @ActorUserID int, @Title nvarchar, @Detail nvarchar, @DecisionDate date, @DecisionNumber nvarchar, @MeetingReference nvarchar, @RelatedDocumentID int |
| usp_A09_CreateDocument | @ClubID int, @ActorUserID int, @Title nvarchar, @Description nvarchar, @Category nvarchar, @StorageKey uniqueidentifier, @OriginalFileName nvarchar, @MediaType nvarchar, @FileSize int |
| usp_A09_CreateHandover | @ClubID int, @ActorUserID int, @OutgoingUserID int, @IncomingUserID int, @Title nvarchar, @Notes nvarchar, @StartDate date |
| usp_A09_CreateTask | @ClubID int, @ActorUserID int, @Title nvarchar, @Description nvarchar, @AssignedToUserID int, @DueDate date, @Priority nvarchar, @RelatedDecisionID int, @RelatedDocumentID int |
| usp_A09_DecisionUpdate | @DecisionID int, @ActorUserID int, @Title nvarchar, @Detail nvarchar, @DecisionDate date, @Archive bit |
| usp_A09_DocumentDownload | @DocumentID int, @ActorUserID int |
| usp_A09_DocumentUpdate | @DocumentID int, @ActorUserID int, @Title nvarchar, @Description nvarchar, @Category nvarchar, @Archive bit |
| usp_A09_HandoverConfirm | @HandoverID int, @ActorUserID int |
| usp_A09_HandoverDetail | @HandoverID int, @ActorUserID int |
| usp_A09_HandoverLink | @HandoverID int, @ActorUserID int, @Kind nvarchar, @RecordID int |
| usp_A09_HandoverTransition | @HandoverID int, @ActorUserID int, @Status nvarchar, @HandoverDate date |
| usp_A09_List | @Kind nvarchar, @ClubID int, @ActorUserID int |
| usp_A09_UpdateTask | @TaskID int, @ActorUserID int, @Status nvarchar, @Title nvarchar, @Description nvarchar, @AssignedToUserID int, @SetAssignee bit, @DueDate date, @SetDueDate bit, @Priority nvarchar |
| usp_Audit_List | @FromUtc datetime2, @ToUtc datetime2, @ActorUserID int, @Module varchar, @ActionName varchar, @Outcome varchar, @EntityType sysname, @EntityID nvarchar, @Page int, @PageSize int |
| usp_Audit_Record | @Module varchar, @ActionName varchar, @EntityType sysname, @EntityID nvarchar, @Outcome varchar, @ErrorCode varchar |
| usp_Audit_ResolveContext | @ActorKind varchar OUTPUT, @ActorUserID int OUTPUT, @ActorPrincipal sysname OUTPUT, @CorrelationID uniqueidentifier OUTPUT |
| usp_Auth_CurrentRoles | (yok) |
| usp_Club_Create | @ClubName nvarchar, @FoundedDate date, @AdvisorName nvarchar, @Description nvarchar, @NewClubID int OUTPUT |
| usp_Club_Deactivate | @ClubID int |
| usp_Club_List | @ActorUserID int |
| usp_Club_Save | @ClubID int, @ActorUserID int, @ClubName nvarchar, @Description nvarchar, @FoundedDate date, @AdvisorName nvarchar, @IsActive bit |
| usp_Club_SetActive | @ClubID int, @IsActive bit |
| usp_Club_Update | @ClubID int, @ClubName nvarchar, @FoundedDate date, @AdvisorName nvarchar, @Description nvarchar |
| usp_Club_UserCandidates | @ClubID int, @ActorUserID int |
| usp_Club_Users | @ClubID int, @ActorUserID int |
| usp_ClubBudget_List | @ActorUserID int, @ClubID int, @AcademicYear char |
| usp_ClubBudget_Save | @ClubID int, @AcademicYear char, @BudgetAmount decimal, @ActorUserID int |
| usp_ClubMembership_Add | @ClubID int, @UserID int, @MembershipType nvarchar |
| usp_ClubMembership_Save | @ClubID int, @UserID int, @MembershipType nvarchar, @IsActive bit, @ActorUserID int |
| usp_ClubMembership_SetActive | @ClubID int, @UserID int, @IsActive bit |
| usp_Collaboration_ActiveClubs | @ActorUserID int |
| usp_Collaboration_Clubs | @CollaborationID int, @ActorUserID int |
| usp_Collaboration_Create | @Title nvarchar, @Description nvarchar, @CreatedByClubID int, @CreatedByUserID int, @RelatedEventID int |
| usp_Collaboration_Detail | @CollaborationID int, @ActorUserID int |
| usp_Collaboration_Invitations | @ActorUserID int |
| usp_Collaboration_Invite | @CollaborationID int, @ClubID int, @ActorUserID int, @Responsibility nvarchar |
| usp_Collaboration_List | @ActorUserID int |
| usp_Collaboration_Respond | @CollaborationID int, @ClubID int, @ActorUserID int, @Decision nvarchar, @ResponseNote nvarchar |
| usp_Collaboration_SetStatus | @CollaborationID int, @Status nvarchar, @ActorUserID int |
| usp_Collaboration_Task_Create | @CollaborationID int, @AssignedClubID int, @Title nvarchar, @Description nvarchar, @DueDate date, @ActorUserID int |
| usp_Collaboration_Task_Update | @CollaborationTaskID int, @Status nvarchar, @ActorUserID int |
| usp_Collaboration_Tasks | @CollaborationID int, @ActorUserID int |
| usp_Equipment_List | (yok) |
| usp_Equipment_Save | (yok) |
| usp_EquipmentAllocation_Release | @EquipmentAllocationID int, @ActorUserID int |
| usp_EquipmentAllocation_Save | (yok) |
| usp_Event_Cancel | @EventID int, @ActorUserID int |
| usp_Event_List | (yok) |
| usp_Event_SaveDraft | @EventID int, @ClubID int, @EventTypeID int, @ActorUserID int, @Title nvarchar, @Description nvarchar, @StartDateTime datetime2, @EndDateTime datetime2, @ExpectedParticipants int |
| usp_Event_Submit | @EventID int, @ActorUserID int |
| usp_EventParticipant_List | @EventID int, @ActorUserID int |
| usp_EventParticipant_Register | @EventID int, @UserID int |
| usp_EventParticipant_SetStatus | @EventID int, @UserID int, @Status nvarchar |
| usp_EventType_List | (yok) |
| usp_EventType_Save | (yok) |
| usp_ExpenseRequest_Create | @EventID int, @AcademicYear char, @ExpenseType nvarchar, @Amount decimal, @RequestedByUserID int, @Description nvarchar, @InitialStatus nvarchar |
| usp_ExpenseRequest_Decide | @ExpenseRequestID int, @Decision nvarchar, @ActorUserID int, @DecisionNote nvarchar |
| usp_ExpenseRequest_List | @ActorUserID int, @ClubID int, @EventID int, @AcademicYear char, @Status nvarchar |
| usp_ExpenseRequest_Submit | @ExpenseRequestID int, @ActorUserID int |
| usp_Hall_List | @ActorUserID int |
| usp_Hall_Save | @HallID int, @ActorUserID int, @HallName nvarchar, @Capacity int, @Location nvarchar, @IsActive bit |
| usp_HallAllocation_List | @ActorUserID int |
| usp_HallAllocation_Release | @EventID int, @ActorUserID int |
| usp_Membership_Create | @ClubID int, @UserID int, @MembershipType varchar |
| usp_Membership_Deactivate | @ClubID int, @UserID int |
| usp_Membership_List | @ClubID int, @IncludeInactive bit |
| usp_Payment_Create | @ExpenseRequestID int, @PaymentAmount decimal, @IdempotencyKey uniqueidentifier, @ActorUserID int, @PaidAt datetime2, @Notes nvarchar |
| usp_Payment_List | @ActorUserID int, @ExpenseRequestID int |
| usp_Report_AssertActor | @ActorUserID int |
| usp_Report_BudgetExpenses | @ActorUserID int, @ClubID int, @AcademicYear char |
| usp_Report_ClubEvents | (yok) |
| usp_Report_EquipmentUsage | (yok) |
| usp_Report_HallUsage | (yok) |
| usp_Resource_AllocateHall | @EventID int, @HallID int, @ActorUserID int |

### Trigger'lar

| Trigger | Tablo | Devre dışı | Olaylar |
|---|---|---|---|
| trg_Audit_ClubBudgets | ClubBudgets | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_ClubDecisions | ClubDecisions | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_ClubDocuments | ClubDocuments | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_ClubMemberships | ClubMemberships | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Clubs | Clubs | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_ClubTasks | ClubTasks | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_CollaborationClubs | CollaborationClubs | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Collaborations | Collaborations | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_CollaborationTasks | CollaborationTasks | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Equipment | Equipment | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_EquipmentAllocations | EquipmentAllocations | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_EventParticipants | EventParticipants | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Events | Events | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_ExpenseRequests | ExpenseRequests | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_HallAllocations | HallAllocations | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Halls | Halls | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_HandoverDecisions | HandoverDecisions | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_HandoverDocuments | HandoverDocuments | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_HandoverTasks | HandoverTasks | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_ManagementHandovers | ManagementHandovers | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Payments | Payments | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Roles | Roles | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_UserRoles | UserRoles | Hayır | INSERT,UPDATE,DELETE |
| trg_Audit_Users | Users | Hayır | INSERT,UPDATE,DELETE |
| trg_ClubBudgets_Enforce_A07 | ClubBudgets | Hayır | INSERT,UPDATE |
| trg_CollaborationTasks_RequireAcceptedClub | CollaborationTasks | Hayır | INSERT,UPDATE |
| trg_EquipmentAllocations_Audit | EquipmentAllocations | Hayır | INSERT,UPDATE,DELETE |
| trg_EventParticipants_Enforce_A07 | EventParticipants | Hayır | INSERT,UPDATE |
| trg_Events_Enforce_A07 | Events | Hayır | INSERT,UPDATE |
| trg_Events_ReleaseAllocations | Events | Hayır | UPDATE |
| trg_ExpenseRequests_Enforce_A07 | ExpenseRequests | Hayır | INSERT,UPDATE |
| trg_HallAllocations_Audit | HallAllocations | Hayır | INSERT,UPDATE,DELETE |

### View'lar ve function'lar

**View'lar:** vw_ReportBudgetExpenses (tanım görünür), vw_ReportClubEvents (tanım görünür), vw_ReportEquipmentUsage (tanım görünür), vw_ReportHallUsage (tanım görünür)

| Function | Tür | Parametreler | Tanım |
|---|---|---|---|
| fn_AuditHmacSha256 | SQL_SCALAR_FUNCTION | @Message varbinary, @SigningKey varbinary | Görünür |
| fn_ClubAvailableBudget | SQL_SCALAR_FUNCTION | @ClubID int, @AcademicYear char | Görünür |


Function dönüş tipi katalog parametrelerinden doğrulandı: `fn_AuditHmacSha256` → `varbinary(32)`; `fn_ClubAvailableBudget` → `decimal(19,2)`. View bağımlılıkları: `vw_ReportBudgetExpenses` → `ClubBudgets`, `Clubs`, `ExpenseRequests`, `Payments`, `fn_ClubAvailableBudget`; `vw_ReportClubEvents` → `Clubs`; `vw_ReportEquipmentUsage` → `Equipment`; `vw_ReportHallUsage` → `HallAllocations`.


# Aşama 2 kapatma eki — 12.12.2026

Bu ek, yukarıdaki ilk envanter bulgularını korur ve aynı gün yeniden alınan canlı kanıtla BLOCKED kalan kontrolleri günceller. Salt okunur çalışma yapıldı. Bu ek, proje SQL dosyalarının çalıştırıldığı anlamına gelmez.

## 1. Hedef DB: etkin runtime ve proje varsayılanı ayrı

**Canlı runtime hedefi: PASS.** Çalışan `web` konteynerinin etkin, sırları ayıklanmış bağlantı ayarları `SERVER=db,1433`, `DATABASE=Societas_Import`, ODBC 18, `Encrypt=yes`, `TrustServerCertificate=no`. Uygulama principal'ı `SocietasAppLogin`; `@@SERVERNAME=791d7003e40e`, `DB_NAME()=Societas_Import`. Bu, şu an çalışan web servisi için `Societas_Import` hedefini kanıtlıyor.

**Proje genelinde kanonik/amaçlanan DB: BLOCKED (belge çelişkisi).** `.env` etkin değeri `Societas_Import` iken `.env.example`, README temiz kurulum yönergeleri, `database/create_database.sql`, birden çok SQL `USE`/guard satırı ve migration guard'ları `Societas` kullanıyor. `Societas_Import` için kaynakta ayrı kurulum/upgrade zinciri yok. Dolayısıyla “aktif web şu an hangi DB'ye bağlanıyor?” kesin; “bu DB repo genelindeki resmî/kalıcı uygulama hedefi mi?” mevcut belgelerden tek başına kesinleşmiyor.

`db` SQL örneğinde üç farklı DB ONLINE: `Societas`, `Societas_A11_Test`, `Societas_Import`. DMV ile gözlenen aktif app oturumu yalnızca `Societas_Import` DB ID'sine bağlıydı. `Societas` kurulum/uygulama belgelerindeki hedeftir; `Societas_A11_Test` test DB'sidir; ikisi de bu canlı app oturumuyla karıştırılmamalıdır. Hedefi `Societas` olarak değiştirme veya migration çalıştırma yapılmadı.

## 2. Kaynak SQL — canlı nesne karşılaştırması

Durumlar hem ad/metadata hem tanım kanıtını ayırır. Kaynak taraması `database/schema`, `database/seed`, `database/migrations` SQL dosyalarını; canlı karşılaştırma `Societas_Import` kataloglarını kapsadı. App principal'ı ile bütün modül tanımları okunabiliyordu. Salt okunur sorgularda `sys.tables`, `sys.columns`, `sys.types`, `sys.sql_modules`, `sys.parameters`, `sys.foreign_keys`, `sys.triggers`, `sys.views`, `sys.sql_expression_dependencies` ve ilgili kataloglar kullanıldı.

### Tablolar

| Karşılaştırma | Sonuç | Kanıt |
|---|---|---|
| 24 kaynak tablo | **EŞLEŞİYOR (kolon adı/kümesi ve adet)** | 24 tablonun kaynak `CREATE TABLE` kolon adları ve canlı kolon kümeleri aynı. Bu, her kolonun tipi/uzunluğu/default/check/indeks tanımının tüm 24 tabloda AST düzeyinde eşit olduğunu iddia etmez; bütün tablo tanımları için bu derinlikte parser/AST diff yapılmadı. |
| `EventTypes` | **FARKLI** | Kaynak şema `EventTypeName` ve `CreatedAt` bekliyor. Canlıda `TypeName` var; `EventTypeName` ve `CreatedAt` yok. `20261208_legacy_core_column_alignment.sql` bu eski şekli dönüştürmek için kaynakta mevcut ancak burada uygulanmadı. |
| `Equipment` | **FARKLI** | Kaynak şema `Quantity`, `OutOfServiceQuantity`, `Description` bekliyor. Canlıda `TotalQuantity`, `OutOfServiceQuantity`, `IsActive` var; `Quantity` ve `Description` yok. Kaynak migration `TotalQuantity` → `Quantity` uyumluluk dönüşümü öngörüyor; bu görevde çalıştırılmadı. |
| `Events` | **FARKLI** | Canlıda kaynak `03_core_management.sql` temel CREATE listesinde olmayan `SubmittedAt` kolonu var; diğer gözlenen core kolon adları karşılık buldu. |
| `ResourceAllocationAudit` | **YALNIZCA CANLIDA** (SQL DDL kaynaklarına göre) | Canlıda 11 kolonlu tablo ve 559 kayıt var. `database/ERD_SOCIETAS_GUNCEL.md` tabloyu adlandırıyor, fakat schema/seed/migration altında CREATE TABLE DDL'si bulunamadı. |
| Yalnız kaynakta tablo | Yok | Taranan schema/seed/migration DDL'sinde canlıda eksik tablo adı bulunmadı. |

Aşama 1 odak tabloları `Users`, `Roles`, `UserRoles`, `Clubs`, `ClubMemberships` canlıda ve kaynak SQL'de mevcut; ad ve kolon kümeleri eşleşti. Canlı kayıt adetleri sırasıyla 3, 3, 3, 1, 1. `Clubs`/`ClubMemberships` oluşturulmadı veya değiştirilmedi.

### Stored procedure'ler

Kaynakta 67 doğrudan `CREATE`/`ALTER PROCEDURE` nesne adı, canlıda 81 procedure var. Yalnız kaynakta procedure yok. Canlıda, taranan SQL tanımlarında olmayan 14 procedure:

`sp_AllocateEquipment`, `sp_CancelEvent`, `sp_CreateEvent`, `sp_GetAvailableResources`, `sp_SubmitEvent`, `usp_Club_Create`, `usp_Club_Deactivate`, `usp_Club_SetActive`, `usp_Club_Update`, `usp_ClubMembership_Add`, `usp_ClubMembership_SetActive`, `usp_Membership_Create`, `usp_Membership_Deactivate`, `usp_Membership_List` — **YALNIZCA CANLIDA**.

58 kaynaklı procedure için canlı parametre adları ve temel SQL türleri kaynak bildirimleriyle eşleşti (**EŞLEŞİYOR: imza düzeyi**). Parametre uzunluğu/precision/default ve tam procedure gövdesi bu 58'inin tamamında normalize/hash karşılaştırmasıyla doğrulanmadı; gövde durumu bu alt küme için **DOĞRULANAMADI**.

Aşağıdaki 9 canlı procedure kaynakta tam gövdeli tanıma sahip olmasına rağmen canlıda parametresiz `AS RETURN 0` placeholder'ı. Adı mevcut olsa da yapı/işlev **FARKLI**; kaynak işlevinin canlıda uygulandığı kanıtlanmıyor:

`usp_Equipment_List`, `usp_Equipment_Save`, `usp_EquipmentAllocation_Save`, `usp_Event_List`, `usp_EventType_List`, `usp_EventType_Save`, `usp_Report_ClubEvents`, `usp_Report_EquipmentUsage`, `usp_Report_HallUsage`.

Bu farklar özellikle A03 core ve A11 reporting kaynaklarının canlı DB ile aynı olmadığını gösteriyor. Hiçbir procedure çalıştırılmadı; sadece `OBJECT_DEFINITION`/parametre katalogları okundu.

### Trigger'lar

- Canlıda 32 tablo trigger'ı var, hepsi etkin; event türleri katalogdan sorgulandı.
- Kaynakta açıkça tanımlanmış 5 iş kuralı trigger'ı canlı isim/tablo/event ile eşleşiyor: dört A07 enforcement trigger'ı ve `trg_CollaborationTasks_RequireAcceptedClub` — **EŞLEŞİYOR (ad/bağlı tablo/olay)**.
- `10_audit_logs.sql` dinamik `trg_Audit_<tablo>` trigger üretim şablonunu ve tablo hedef listesini içeriyor. 24 canlı `trg_Audit_*` bu jeneratörün listesi ve INSERT/UPDATE/DELETE olaylarıyla **EŞLEŞİYOR (jeneratör metadata'sı)**; her üretilmiş gövdenin kaynak şablona hash karşılaştırması yapılmadı.
- `trg_EquipmentAllocations_Audit`, `trg_HallAllocations_Audit`, `trg_Events_ReleaseAllocations` — **YALNIZCA CANLIDA**; taranan SQL kaynaklarında bu isimlerle DDL bulunmadı.

### View'lar ve bağımlılıklar

| View | Durum | Canlı tanım/bağımlılık |
|---|---|---|
| `vw_ReportBudgetExpenses` | **EŞLEŞİYOR (tanım amacı/bağımlılıklar)** | Tam raporlama view'ı; `Clubs`, `ClubBudgets`, `ExpenseRequests`, `Payments`, `fn_ClubAvailableBudget` kullanıyor. |
| `vw_ReportClubEvents` | **FARKLI** | Canlı placeholder yalnız `SELECT ClubID FROM dbo.Clubs`; kaynak rapor view'ı etkinlik, kulüp, etkinlik türü ve filtre alanlarını birleştiriyor. |
| `vw_ReportEquipmentUsage` | **FARKLI** | Canlı placeholder yalnız `SELECT EquipmentID FROM dbo.Equipment`; kaynak rapor view'ı ekipman tahsis/etkinlik rapor alanlarını tanımlıyor. |
| `vw_ReportHallUsage` | **FARKLI** | Canlı placeholder yalnız `SELECT HallAllocationID FROM dbo.HallAllocations`; kaynak rapor view'ı salon/etkinlik rapor alanlarını tanımlıyor. |

Dört view adı kaynak ve canlıda var; yalnız birinin tam raporlama tanımı canlıda. Tanımlar `sys.sql_modules` üzerinden görünür; bu nedenle fark, görünürlük engeli değil içerik farkıdır.

### Function'lar ve diğer bileşenler

- Kaynakta 2 function, canlıda 2 function: **eksik function sayısı 0**. `fn_AuditHmacSha256` (`varbinary(32)`, iki parametre) ve `fn_ClubAvailableBudget` (`decimal(19,2)`, `@ClubID int`, `@AcademicYear char`) ad/tür/imza düzeyinde karşılıklı mevcut. Gövdeler okunabilir; bu kapanışta tam normalleştirilmiş metin hash karşılaştırması yapılmadığından gövde birebirliği **DOĞRULANAMADI**.
- Index/constraint canlı envanteri: 61 index, 28 PK, 12 unique, 49 FK, 38 check, 50 default. FK'ler etkin. Tam kaynak DDL ile her index/constraint'in kolon, filter ve expression tanımı seviyesinde toplu eşitlik karşılaştırması **DOĞRULANAMADI**.
- Canlıda sequence ve kullanıcı tanımlı type yok (0/0). Taranan schema kaynaklarında beklenen ek sequence/type tanımı da bulunmadı.
- Resmî proje dosyalarında function sayısı veya başka SQL nesneleri için ayrı asgari adet şartı bulunamadı; schema dosyaları ve README kurulum sırası nesnelerin kaynak gereksinimi olarak kullanıldı. Bu nedenle function eksiği 0; kalan farklar yukarıda nesne bazında kaydedildi.

## 3. TLS — gerçek uygulama bağlantısı

| Kontrol | Sonuç | Kanıt |
|---|---|---|
| Etkin ODBC ayarları | **PASS** | Çalışan web konteyneri: ODBC Driver 18, `SERVER=db,1433`, `DATABASE=Societas_Import`, `Encrypt=yes`, `TrustServerCertificate=no`. Sırlar rapora yazılmadı. |
| Uygulama oturumu doğru hedefte | **PASS** | Gerçek `SocietasAppLogin` SPID 64; `DB_NAME()=Societas_Import`; server `791d7003e40e`. |
| Oturum şifrelemesi | **PASS** | Oturum açık tutulurken DBA'nın salt okunur DMV sorgusu aynı SPID 64 için `encrypt_option=TRUE`, `auth_scheme=SQL` döndürdü. App login'in doğrudan DMV yetkisi yok; DBA gözlemi aynı oturumu ölçtüğü için engel aşıldı ve app principal'a yetki verilmedi. |
| Sertifika doğrulaması | **PASS (bağlantı doğrulaması)** | Aynı gerçek app DSN'sinde `TrustServerCertificate=no` iken SQL bağlantısı ve `SELECT 1` başarılı. ODBC 18'in sertifika güven/isim doğrulamasını atlamadan handshake tamamlandı. Ayar gevşetilmedi. |
| Sertifika envanteri | **DOĞRULANAMADI** | Thumbprint, issuer ve sertifika dosyası ayrıca okunmadı. Bu, gerçek ODBC doğrulamalı handshake sonucunu değiştirmez; bu ayrı envanter ayrıntısı isteniyorsa DBA/host sertifika metadata erişimi gerekir. |

## 4. Tam kayıt sayıları ve asgari gereksinim açığı

Bu ek için tüm tablolar `Societas_Import` açıkça seçilerek `COUNT_BIG(*)` ile sayıldı. Tanım/master tabloları için en az 10; işlem tabloları için en az 30 sınıf kuralı uygulandı. `AuditSigningKeys` tekil güvenlik anahtarı/config tablosudur; sentetik örnek veri adedine tabi tutulmadı.

| Tablo | Sınıf | COUNT_BIG | Min. | Açık | Durum |
|---|---|---:|---:|---:|---|
| AuditLogs | İşlem/audit | 2 | 30 | 28 | Yetersiz |
| AuditSigningKeys | Tekil güvenlik/config | 0 | — | — | Gereksinim dışı; anahtar provision durumu ayrı |
| ClubBudgets | İşlem | 0 | 30 | 30 | Yetersiz |
| ClubDecisions | İşlem | 0 | 30 | 30 | Yetersiz |
| ClubDocuments | İşlem | 0 | 30 | 30 | Yetersiz |
| ClubMemberships | İlişki/işlem | 1 | 30 | 29 | Yetersiz |
| Clubs | Tanım/master | 1 | 10 | 9 | Yetersiz |
| ClubTasks | İşlem | 0 | 30 | 30 | Yetersiz |
| CollaborationClubs | İlişki/işlem | 0 | 30 | 30 | Yetersiz |
| Collaborations | İşlem | 0 | 30 | 30 | Yetersiz |
| CollaborationTasks | İşlem | 0 | 30 | 30 | Yetersiz |
| Equipment | Tanım | 2 | 10 | 8 | Yetersiz |
| EquipmentAllocations | İşlem | 3 | 30 | 27 | Yetersiz |
| EventParticipants | İşlem | 0 | 30 | 30 | Yetersiz |
| Events | İşlem | 7 | 30 | 23 | Yetersiz |
| EventTypes | Tanım | 3 | 10 | 7 | Yetersiz |
| ExpenseRequests | İşlem | 0 | 30 | 30 | Yetersiz |
| HallAllocations | İşlem | 2 | 30 | 28 | Yetersiz |
| Halls | Tanım | 2 | 10 | 8 | Yetersiz |
| HandoverDecisions | İlişki/işlem | 0 | 30 | 30 | Yetersiz |
| HandoverDocuments | İlişki/işlem | 0 | 30 | 30 | Yetersiz |
| HandoverTasks | İlişki/işlem | 0 | 30 | 30 | Yetersiz |
| ManagementHandovers | İşlem | 0 | 30 | 30 | Yetersiz |
| Payments | İşlem | 0 | 30 | 30 | Yetersiz |
| ResourceAllocationAudit | İşlem/audit | 559 | 30 | 0 | Yeterli |
| Roles | Tanım | 3 | 10 | 7 | Yetersiz |
| UserRoles | İlişki/işlem | 3 | 30 | 27 | Yetersiz |
| Users | Tanım/master | 3 | 10 | 7 | Yetersiz |

Altı tanım/master tablosunun tamamı asgari 10'un altında. `ResourceAllocationAudit` yeterli olan tek işlem tablosu; `AuditSigningKeys` örnek veri tablosu olarak sınıflandırılmadı.

## 5. Kapatma durumu

| Kontrol | Sonuç | Son kanıt / kalan iş |
|---|---|---|
| Aktif web'in doğru örnek ve veritabanı | **PASS (runtime)** / **BLOCKED (repo genelindeki niyet)** | Web `db/Societas_Import`'a bağlı. README, `.env.example`, clean setup ve migration guard'ları `Societas` diyor. Yetkili proje kararı ile tek hedef adı netleştirilmeli; bu görevde yapılandırma değiştirilmedi. |
| `SELECT 1`, sürüm, hedef | **PASS** | Aktif uygulama bağlantısı ve metadata kanıtı. |
| Canlı nesne envanteri | **PASS** | 28 table, 81 proc, 32 trigger, 4 view, 2 function; katalog görünürlüğü app principal ile mevcut. |
| Kaynak/live fark analizi | **PASS (karşılaştırma yapıldı)** | Yukarıdaki EŞLEŞİYOR/FARKLI/YALNIZCA CANLIDA durumları. 58 proc yalnız imza düzeyinde eşleşti; fonksiyon gövdeleri, bu proc alt kümesinin gövdeleri ve tüm index/constraint DDL derin karşılaştırması **DOĞRULANAMADI**. |
| Örnek veri eşikleri | **FAIL (gereksinimler karşılanmıyor)** | 27 kural kapsamındaki tablodan 26'sı yetersiz; bir işlem tablosu yeterli. Config tablosu istisna. |
| App oturum TLS ve sertifika doğrulaması | **PASS** | Aynı app SPID için DMV `TRUE`; strict `TrustServerCertificate=no` bağlantısı başarılı. Sertifika thumbprint/issuer envanteri ayrıca alınmadı. |
| DB/şema/veri değişmedi | **PASS** | Yalnız SELECT/katalog/COUNT_BIG ve kaynak dosya okumaları. DML, DDL, migration, seed, fixture, iş kuralı testi, volume silme veya servis recreate yok. |

**Aşama 2'nin denetim kontrolleri ve önceki BLOCKED maddeler tamamlandı.** Bununla birlikte uygulama şema eşitliği **FAIL** (canlı placeholder'lar/legacy farklar), örnek veri eşiği **FAIL**, proje genelindeki DB niyeti **BLOCKED**. Bu nedenle sistemin Aşama 3 veri hazırlığına güvenli şekilde hazır olduğu veya uygulama şemasının kaynakla eşitlendiği sonucuna varılamaz. Hiçbir fark bu görevde düzeltilmedi.

## 6. Aşama 3 öncesi kalan eksikler ve gereken kesin işlemler

1. **DB hedef kararını yazılı olarak netleştir:** çalışan deployment hedefi `Societas_Import`; repo kurulum/default hedefi `Societas`. Proje sahibi/DBA birini kanonik hedef olarak belirlemeli ve README, `.env.example`, setup/migration guard'ları ile aktif `.env` arasındaki sapmayı kontrollü biçimde uzlaştırmalı. Bu rapor sırasında hedef değiştirilmemeli.
2. **Canlı şema uyumsuzluğunu planla:** DBA önce ayrı disposable DB/verified backup değerlendirmesi yapmalı; `20261208_legacy_core_column_alignment.sql` ve `20261208_core_backend_repair.sql` hedef DB guard'larını incelemeli. `Societas_Import`'ta doğrudan migration çalıştırma bu görev kapsamı dışı ve öncesinde hedef/backup/onay şart.
3. **Placeholder nesneleri gerçek kaynak tanımlarıyla eşleştir:** dokuz procedure ve üç view canlı tanımı placeholder. Migration/repair planı bunları kaynak gövdeleriyle karşılaştırıp test hedefinde doğrulamalı. 14 legacy live-only procedure ile üç live-only trigger için korunma/kullanım kararı verilmeli; `ResourceAllocationAudit` DDL'si kaynak kontrolüne eklenmeli veya ERD'nin canlı-only istisnası olarak belgelendirilmeli.
4. **Tam parity raporunu tamamla:** 58 procedure body, 2 function body, 24 dinamik audit trigger body ve tüm index/constraint column/expression/filter tanımları normalized DDL/AST farkı ile doğrulanmalı. Sadece ad ve imza uygulama davranışını kanıtlamaz.
5. **Örnek veri hedefini ve planını belirle:** altı master tabloyu 10'a; yetersiz tüm operasyon tablolarını 30'a getirecek ilişkisel ve sentetik veri tasarla. `AuditSigningKeys` gerçek güvenlik anahtarı olduğundan sahte toplu kayıt üretme. Önce ayrı test DB'de ilişki/iş kuralı planı hazırlanmalı; bu görevde seed eklenmedi.
6. **Tam veri eşiği ve şema doğrulamasından sonra Aşama 3:** ancak hedef DB kararı, migration kapsamı, test DB sonucu ve kullanıcı onayı hazır olduğunda uygulamaya geç.

## 7. Kapatma ekinde çalıştırılan salt okunur kontroller

- Mevcut `docs/ASAMA_02_VERITABANI_ENVANTERI.md`, compose, etkin `.env` içinden yalnız hedef/port/login anahtarları, `.env.example`, README, setup/migration SQL guard'ları, schema/seed/migration SQL kaynakları ve ERD incelendi; parola/secret değeri raporlanmadı.
- `docker compose ps`; canlı app ODBC DSN ayarlarının sır içermeyen alanları; `SELECT @@SERVERNAME, DB_NAME(), @@VERSION`; app bağlantısıyla `SELECT 1`.
- Açık bırakılan uygulama SPID 64 için DBA salt okunur DMV: `SELECT session_id,login_name,encrypt_option,auth_scheme,database_id,DB_NAME(database_id) FROM sys.dm_exec_sessions JOIN sys.dm_exec_connections ...`. Sonuç `SocietasAppLogin`, `TRUE`, `SQL`, `Societas_Import`.
- `sys.databases` üzerinden `Societas`, `Societas_A11_Test`, `Societas_Import` durumları; her biri ONLINE.
- `COUNT_BIG(*)` ile rapordaki 28 tablo; obje/kolon/parametre/tanım/dependency katalog sorguları; kaynak SQL ad/imza taraması.
- Bir ilk COUNT_BIG sorgusu SQL alias sözdizim hatası verdi ve sonuç üretmedi; düzeltilmiş `RecordCount` alias'lı sorgu 28 tablo için başarıyla sonuçlandı.
- Hiçbir `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER`, `DROP`, `TRUNCATE`, migration, seed, fixture veya canlı iş akışı testi çalıştırılmadı.
