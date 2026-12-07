# Aşama 11 — Raporlama SQL katmanı

Durum: SQL nesneleri ve tasarım belgeleri hazır; canlı SQL Server doğrulaması BLOCKED. Bu teslim A12 Flask route/repository/ekran geliştirmesini başlatmaz.

## Veri kaynakları ve hesaplamalar

### Salon kullanımı — `vw_ReportHallUsage`

Kaynaklar: `HallAllocations → Halls`, `Events`, `Clubs`, `EventTypes`. Her geçmiş tahsis bir satırdır. Tahsis ve etkinlik durumları birlikte gösterilir. `ScheduledUsageMinutes`, yalnızca tahsis `Active` ve etkinlik `Submitted`/`Approved` ise etkinliğin planlanan başlangıç-bitiş farkıdır; etkin fiili kullanım veya doluluk oranı değildir. İptal edilmiş tahsisler ve iptal edilmiş etkinlikler geçmişte kalır, ancak süre toplamına 0 verir.

`usp_Report_HallUsage`: yarı açık tarih aralığı kullanır (`event end > from`, `event start < to`), isteğe bağlı salon, etkinlik durumu ve tahsis durumu filtreler. Eşit veya ters tarih sınırı reddedilir. Koordinatör tüm kulüpleri, aktif kulüp üyeleri yalnızca kendi kulüp tahsislerini görür.

### Kulüp ve etkinlik — `vw_ReportClubEvents`

Kaynaklar: `Clubs`, `Events`, `EventTypes`, `EventParticipants`. Etkinliği olmayan kulüp için de NULL etkinlikli bir satır üretilir. Katılımcılar, etkinlik başına önce toplanır ve sonra etkinliğe bağlanır; diğer JOIN'ler katılımcı sayısını çoğaltamaz. `RegistrationCount`, `Registered` veya `Attended` durumundaki mükerrer olmayan kullanıcıları; `AttendedCount` yalnızca `Attended` kullanıcılarını sayar. `Cancelled` kayıtlar iki sayımdan da çıkar. `ExpectedParticipants` gerçekleşen katılım değildir.

`usp_Report_ClubEvents`: etkinliğin tarih aralığıyla kesişmesini baz alır; kulüp, etkinlik türü ve durum filtreleri alır. `FilteredClubEventCount` mevcut filtreler sonrası kulüp başına etkinlik adedidir. Aktif kulüp üyeleri kendi kulüplerini, koordinatör tüm kulüpleri görür.

### Bütçe ve gider — `vw_ReportBudgetExpenses`

Kaynaklar: `Clubs`, `ClubBudgets`, `ExpenseRequests`, `Payments` ve var olan `dbo.fn_ClubAvailableBudget`. Gider toplamı bütçe başına, ödeme toplamı önce gider başına toplanır; ödeme JOIN'i gider tutarlarını çoğaltamaz. Yalnızca `Approved` giderler onaylanan gider ve ödenen toplam/ödenmemiş onaylı gider hesabına girer. `Rejected`, `Pending` ve `Draft` talepler bütçe kullanımına eklenmez. Ödenmemiş onaylı talepler `AvailableBudget` hesabında tam tutarıyla düşülür; bu Stage 06 function ile aynı kuraldır.

Bütçesi olmayan kulüpler raporda `HasBudget=0`, bütçe/available gösteriminde 0 ile temsil edilir. View içindeki ham `BudgetAmount` ve `AvailableBudget` bütçesiz kulüpte NULL kalabilir; procedure görünümü sıfıra normalleştirir. Belirli akademik yıl istendiğinde o yılda bütçesi olmayan görünür kulüpler de `HasBudget=0` satırıyla döner. Mevcut bütçe function'ı olmayan (kulüp, yıl) için NULL döndürür. `usp_Report_BudgetExpenses`, kulüp ve `YYYY-YYYY` akademik yılı filtreleri sunar. Coordinator ve Financial Officer tüm kulüpleri; diğer kullanıcılar yalnızca aktif `Club Representative` rolü ve aktif temsilci üyeliği bulunan kulübü görebilir.

### En çok tahsis edilen ekipman — `vw_ReportEquipmentUsage`

Kaynaklar: `Equipment`, `EquipmentAllocations`, `Events`, `Clubs`. Bu modelde ayrı bir ekipman talebi tablosu bulunmuyor; bu nedenle talep miktarı uydurulmaz. `AllocationQuantity` kayıtta tutulan tahsis miktarıdır; `HistoricalAllocationQuantity` tüm dahil edilen tahsis kayıtlarını, `ActiveAllocatedQuantity` yalnızca aktif tahsis + `Submitted`/`Approved` etkinlik miktarını, `CancelledAllocationQuantity` iptal edilmiş tahsis/etkinlik miktarını verir. Kullanılmamış ekipman da görünür (`@IncludeUnused=1` varsayılanı). Sıralama aktif miktar azalan, sonra ad ve ID artandır.

`usp_Report_EquipmentUsage`: yarı açık etkinlik zaman aralığı, ekipman, tahsis durumu ve kullanılmamış envanteri içerme filtrelerini alır. Koordinatör tüm raporu, aktif kulüp üyeleri yalnızca kendi kulüp etkinliklerinin tahsislerini görür; ortak envanter bilgisindeki kullanılmamış ekipman tüm aktif kullanıcılara açıktır.

## SQL nesneleri ve uygulama sınırı

- Migration: `database/schema/11_reporting.sql` — şema 11'den önceki kaynakları doğrular; mevcut nesneleri silmez. View'ları `CREATE` stub + `ALTER` ile günceller.
- Yetki: `database/security/11_reporting_app_permissions.sql` — `SocietasAppRole` için yalnızca dört procedure `EXECUTE` izni verir; doğrudan view `SELECT` grant etmez.
- Read-only metadata smoke testi: `database/tests/11_verify_reporting_metadata.sql`.
- Fresh setup sırası: setup betiği schema/10'dan sonra schema/11 ve izin migration'larından sonra security/11'i çağırır.

SQL procedure'ler `@ActorUserID` alır ve `usp_Report_AssertActor` A10 imzalı `SESSION_CONTEXT` kullanıcısının ID ile eşleşmesini zorunlu kılar. A12 Flask backend bu değeri yalnızca doğrulanmış oturumdan üretmeli; request body/query-string'den kimlik kabul etmemeli ve bu procedures dışındaki view'lara erişim vermemelidir. A12'e ait route, repository, template ve frontend bu aşamada uygulanmadı.

## Performans yaklaşımı

Rapor view'ları yalnızca rapor için gereken kolonları döndürür; rapor katmanı için yeni indeks eklenmedi. A03/05/06 kaynaklarında tarih, durum, kulüp, ödeme ve katılımcı sorgularına hizmet eden indeksler zaten tanımlı. Gerçek plan/IO istatistiği alınamadığından ek indeks için ölçülebilir kanıt yoktur.

## Ek özelliklerin raporlama uygunluğu

İş birliği (`Collaborations`), kurumsal hafıza/devir (`ClubDocuments`, `ClubDecisions`, `ClubTasks`, `ManagementHandovers`) ve audit (`AuditLogs`) için özel raporlar zorunlu dört rapora eklenmedi. Bütçe kontrolü var olan finance function'ı kullanır; kaynak uygunluğu mevcut tahsis kayıtları ile raporlanır; performans için güvenilir sinyal kayıtlı katılımcı/katılım sayılarıdır. Gerçek etkinlik memnuniyeti/sonuç KPI'sı veya bağımsız ekipman talep verisi mevcut modelde yoktur.
