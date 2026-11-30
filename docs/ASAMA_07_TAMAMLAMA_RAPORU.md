# Societas — Aşama 07 Tamamlama Raporu

Tarih: 27 Kasım 2026  
Durum: **TAMAMLANDI** (K5–K10 kapsamı; aşağıdaki sınırlamalarla)

## 1. Amaç ve başlangıç durumu

Project B kişisel hesaplaması talimattaki `097` son üç hanesine göre `S=16`, `R=5` ve K5–K10 olarak doğrulandı. Başlangıç branch'i `main` idi. Çalışma ağacında Aşama 05/06'dan kalan değişiklikler ve untracked dosyalar vardı; silinmedi veya yeniden yazılmadı.

Mevcut canlı LocalDB kataloğunda K5–K10 enforcement trigger'ları ve participant kayıt prosedürleri yoktu. Mevcut `sp_ReviewEvent`, `sp_AllocateHall`, `usp_ExpenseRequest_Create` ve `EventParticipants` durum modeli incelendi. Önceden var olan kayıtlar: Events 7, Users 2, Clubs 1, HallAllocations 2, EventParticipants 0; Stage 06 finance tabloları boştu.

## 2. İncelenen şema ve ilişkiler

SQL katalog doğrulaması:

- `Events`: `ClubID`, `StartDateTime DATETIME2`, `EndDateTime DATETIME2`, `ExpectedParticipants`, `Status`; `CK_Events_DateRange` zaten `EndDateTime > StartDateTime` şartını içeriyordu. Event status değerleri Draft, Submitted, Approved, Rejected, Cancelled.
- `Clubs.IsActive`; `Halls.Capacity INT`, `Halls.IsActive`; `HallAllocations(EventID, HallID, AllocationStatus)` ve yalnızca Active kayıtlar için event başına tek salon sağlayan filtered unique index.
- `EventParticipants(EventID, UserID, Status)` ve unique event/user kısıtı; durumlar Registered, Cancelled, Attended.
- `ClubBudgets.BudgetAmount` ve `ExpenseRequests.Amount` `DECIMAL(19,2)`; giderler `ClubBudgetID`, kulüp ve etkinliğe bağlı.
- SQL Server: LocalDB, 17.0.4025.3 / SQL Server 2025; DB compatibility level 170. Hedef SQL Server 2016 çalıştırılmadı.

## 3. Uygulanan değişiklikler

Yeni migration [07_personal_rules_k5_k10.sql](/D:/Projects/Sociates%20Clup%20Managament%20System/database/schema/07_personal_rules_k5_k10.sql) K5–K10’u trigger seviyesinde güvenceye alır; yeni yardımcı indeksleri ve participant stored procedure'lerini ekler; mevcut event review, hall allocation ve expense creation prosedürlerini günceller. Migration canlı LocalDB'ye uygulandı ve ikinci çalıştırması da hatasız tamamlandı.

Yeni SQL nesneleri:

- Trigger'lar: `trg_Events_Enforce_A07`, `trg_ExpenseRequests_Enforce_A07`, `trg_ClubBudgets_Enforce_A07`, `trg_EventParticipants_Enforce_A07`.
- Prosedürler: `usp_EventParticipant_Register`, `usp_EventParticipant_SetStatus`.
- İndeksler: `IX_Events_Club_Start_Status_A07`, `IX_EventParticipants_User_Status_Event_A07`.

Düzeltilen prosedürler: `sp_ReviewEvent` (onaydan önce kullanıcı ve kulüp kilidi), `sp_AllocateHall` (Submitted event'e ön tahsis), `usp_ExpenseRequest_Create` (Approved event durumu kilit altında doğrulanır; transaction ve rollback). A06 `usp_ExpenseRequest_Decide` zaten bütçe satırını kilitliyordu; yeni trigger doğrudan DML ile yapılan aşımı da engeller.

Flask `ParticipantRepository` artık participant insert/reactivation ve status update için A07 stored procedure'lerini çağırıyor. SQL oturumu filtered index uyumlu ANSI ayarlarıyla başlatılıyor. Finans ve katılımcı API'leri A07 iş kuralı hatalarını güvenli mesajla HTTP 409 Conflict olarak döndürüyor.

## 4. K5–K10 kurallarının sonucu

Detaylı resmi metin, tablo/kolon, SQL nesnesi, backend işlemi, pozitif/negatif/boundary testleri ve gerçek sonuçlar [Kural Matrisi](/D:/Projects/Sociates%20Clup%20Managament%20System/docs/ASAMA_07_KURAL_MATRISI.md) dosyasındadır.

- **K5 — VERIFIED:** aynı kulüp/takvim gününde en fazla iki Approved event. Kulüp satır kilidi ve review prosedüründe ön kilitlemeyle eşzamanlı onay da sınır içinde tutuldu.
- **K6 — VERIFIED:** pasif kulüp, aktif salon tahsisi/salonu olmayan event onaylanamaz; tarih aralığı mevcut CHECK ile korunur.
- **K7 — VERIFIED:** Approved gider toplamı DECIMAL ile ayrılmış yıllık bütçeyi aşamaz. Reddedilmiş gider sayılmaz; ödenmemiş onaylı gider sayılır. Mevcut onay prosedürü ve direct DML trigger'ı aynı toplamı korur.
- **K8 — VERIFIED:** gider yalnızca Approved event için oluşturulur. Stored procedure ve direct INSERT trigger'ı doğrular.
- **K9 — VERIFIED:** aktif salon kapasitesi aşılmaz; `Registered` ve `Attended` sayılır, `Cancelled` sayılmaz. Kayıt veya event onayı sırasında mevcut kapasite de kontrol edilir.
- **K10 — VERIFIED:** yalnızca Approved event'lerdeki aktif Registered satırları için `Start1 < End2 AND Start2 < End1` koşulu uygulanır. Kullanıcı başına transaction application lock eşzamanlı kaydı serileştirir.

Mevcut modelde participant için `Approved` status'u yoktur. Kural, mevcut `Registered`/`Cancelled`/`Attended` lifecycle'ına çevrildi: `Registered` aktif/teyit edilmiş kayıt; iptal edilmiş kayıt yer açar. Ayrıca mevcut filtered unique index event başına tek Active salonu garanti ettiği için kapasite tek salon kapasitesidir; multi-hall kapasite toplamı uygulanmadı.

## 5. Testler ve doğrulama

Tüm test kimlikleri, beklenen/gerçek sonuçlar ve hata düzeltme döngüsü [Test Sonuçları](/D:/Projects/Sociates%20Clup%20Managament%20System/docs/ASAMA_07_TEST_SONUCLARI.md) dosyasındadır.

- Önceki A07 rapor snapshot'ında normal Python suite 28 keşif / 18 PASS / 10 SKIP idi. Son birleşik suite bu sonucu supersede etti: 32 keşif / 22 PASS / 10 SKIP / 0 FAIL; canlı A06/A07 testleri ayrıca opt-in çalıştırıldı.
- Opt-in gerçek SQL Server A07 suite: **9/9 PASS**; K5 ve K9/K10 concurrency ayrı SQL bağlantıları kullandı.
- Opt-in A06 canlı Flask/SQL API regresyonu: **1/1 PASS**, gerçek login fixture'ları ve A06 SQL procedures.
- A06 SQL procedure/constraint/draft/overrun doğrulamaları ve üç concurrent SQL pair: PASS.
- A05 SQL regresyonu: **7/7 PASS**, test transaction rollback edildi.
- Python `compileall`, finans/katılımcı JavaScript `node --check`, `git diff --check`: PASS.

## 6. Hata ve düzeltmeler

Canlı testler sırasında bulunan sorunlar düzeltildi: K6 onayı için gerekli ön tahsis akışı mevcut `sp_AllocateHall` tarafından mümkün değildi; Submitted event tahsisi açıldı. Filtered index için Python ODBC session SET seçenekleri eksikti; bağlantı açılışında ayarlandı. Trigger eklenmiş Events tablo test fixture'ında çıplak `OUTPUT` kullanılamıyordu; test insert'i düzeltildi. Fixture cleanup kapsamı testler arasında paylaşılan kaynakları silmeyecek şekilde ayrıldı. Fake repository'nin enjekte edilen DB hatasını görmezden gelmesi düzeltilip API error mapping tekrar doğrulandı.

## 7. Yedek, veri koruma ve güvenlik

Migration öncesi [Societas_pre_asama07_20261127.bak](/D:/Projects/Sociates%20Clup%20Managament%20System/database/backups/Societas_pre_asama07_20261127.bak) COPY_ONLY/CHECKSUM ile alındı; `RESTORE VERIFYONLY ... WITH CHECKSUM` geçerli döndü. Backup `.gitignore` kapsamında.

Test teardown sonrası `ClubBudgets=0`, `ExpenseRequests=0`, `Payments=0`; `Events=7`, `Users=2`, `Clubs=1`, `HallAllocations=2`, `EventParticipants=0`. Tagged test kullanıcı, kulüp, salon, event, allocation, participant, budget ve expense kayıtları temizlendi.

Bu A07 test turunda kullanılan LocalDB Windows admin bağlantısı `YUSUF\yusuf`, `dbo`, `sysadmin=1`, `db_owner=1` idi; yetkileri değiştirilmedi. A06 kapanışından sonra `SocietasAppLogin` / `SocietasAppRole` ayrıca oluşturulup browser/API izin testlerinden geçti; ayrıntı [veritabanı uygulama hesabı raporundadır](VERITABANI_UYGULAMA_HESABI_GUVENLIK.md). Sysadmin/DB owner hâlâ trigger/schema değiştirebilir; uygulama Flask'ı least-privilege principal ile başlatmalıdır.

## 8. Eksik kalan işler ve sınırlamalar

- SQL Server 2016 parser/runtime bu ortamda yoktur. Kod 2016'da bulunan nesne/ifade biçimlerini hedeflese de doğrudan 2016 instance testi **BLOCKED**; gerçek doğrulama SQL Server 2025/compatibility 170'te yapıldı.
- Aşama 7'de event review için mevcut Flask route'u bulunmadı; event review SQL stored procedure üzerinden doğrulandı. Katılımcı ve finance Flask yolları uygulama değişikliklerine göre test edildi.
- SQL Server 2016 runtime mevcut makinede yok; live SQL doğrulaması SQL Server 2025 LocalDB/compatibility 170'te gerçekleşti.
- Bir etkin mevcut kullanıcının parola hash'i Werkzeug biçiminde değil ve mevcut login bu hesabı reddediyor. Hash/parola sıfırlaması bu regresyon işi kapsamında yapılmadı; Aşama 08'e koşullu geçiş maddesi olarak takip edilir.

## 9. Kabul ölçütleri ve nihai durum

K5–K10 veritabanında uygulandı ve canlı SQL pozitif, negatif, boundary ve eşzamanlılık testlerinden geçti. Backend DB hata mesajı aktarımı, transaction sonrası veri tutarlılığı ve A05/A06 regresyonları doğrulandı. İlgili üç istenen A07 raporu oluşturuldu. Aşama 7 için kritik doğrulama engeli kalmadığından **AŞAMA 07 TAMAMLANDI**.

Aşama 8'e geçiş: K5–K10 işi hazır ve yeni A06 kapanışıyla browser E2E ile least-privilege DB principal eksikleri kapatıldı. Proje genelinde geçiş **KOŞULLUDUR**: bir etkin mevcut kullanıcı için hash/parola reseti yetkili sahibi tarafından yapılmalı veya hesap kullanılmıyorsa durumu teyit edilmelidir. SQL Server 2016 hedefi de runtime mevcut olduğunda test edilmelidir.

## Proje ilerleme kaydı ve A08 kapısı — 2026-11-27

- A05 katılımcı regresyonu, A06 bütçe/finans kabulü ve A07 K5–K10 SQL iş kuralları bu kapanışta yeniden test edildi. Birleşik suite 32 test buldu: 22 PASS, 10 SKIP, 0 FAIL. SKIP'ler opt-in canlı A06/A07 testleridir; bunların canlı karşılıkları ayrı ayrı 1/1 ve 9/9 PASS oldu.
- A06 gerçek 5057 Chrome E2E, API status/body, SQL state ve tagged fixture cleanup kanıtı `docs/asama06-butce-finans.md` içindedir. DB uygulama hesabı izin kanıtı `docs/VERITABANI_UYGULAMA_HESABI_GUVENLIK.md` içindedir. A07 kural/test matrisi ve güncel sonuçları bu rapor ile `docs/ASAMA_07_TEST_SONUCLARI.md` ve `docs/ASAMA_07_KURAL_MATRISI.md` dosyalarındadır.
- **A06: KABUL EDİLDİ.** Gerçek tarayıcı, HTTP, SQL, yetkisiz işlem reddi, overpayment, concurrency ve test verisi temizliği kriterleri doğrulandı.
- **A08: KOŞULLU HAZIR.** LocalDB'de bir mevcut hesabın hash formatı desteklenmiyor; hesap/parola sahip teyidi yapılmadı ve değiştirilmedi. SQL Server 2016 runtime bulunmadığı için hedef sürüm doğrulaması BLOCKED. Bu iki konu A08 giriş kapısı/erken iş listesinde açık kalmalı.
- Hiçbir admin üyeliği değiştirilmedi. Test kayıtları temizlendi; gerçek kullanıcı/kulüp/event temel sayımları korundu. Mevcut çalışma ağacındaki önceden var olan dosyalar korunmuştur.
