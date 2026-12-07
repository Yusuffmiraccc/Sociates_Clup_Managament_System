# SOCIETAS — Tam Proje Denetimi ve Gereksinim Doğrulama Raporu

**Denetim tarihi:** 05.12.2026  
**Karar:** **NOT READY**  
**Kapsam:** Resmi assignment PDF, proje planı DOCX ve Aşama 1 TXT erişilebilir dosyalar arasında bulunamadı. Bu rapor, kullanıcının sağladığı denetim talebinde açıkça sayılan gereksinimlere dayanır; resmi belgelerden çıkarılmış eksiksiz bir uygunluk matrisi değildir.

## 1. Yönetici özeti

Depoda Flask + pyodbc uygulaması, SQL Server şema/migration dosyaları, beş HTML sayfası, Python testleri ve A05–A10 aşama raporları vardır. İş birliği, kurumsal hafıza, katılımcı ve finans modülleri kodlanmıştır. Bunlar yedi zorunlu ekranın veya tüm ürünün çalıştığını kanıtlamaz.

Denetimde 68 Python testi çalıştı: 55 geçti, 13 SQL Server testinin tümü atlandı, başarısız test olmadı. Python compileall ve dört JavaScript sözdizimi kontrolü geçti. SQL Server bağlantısı kurulamadı; Docker API erişimi reddedildi. Canlı DB metadata'sı, kayıt sayıları, gerçek SQL nesne yürütmesi ve kullanıcı uçtan uca akışları doğrulanmadı.

Kaynaklarda 38 prosedür, 5 açık trigger, 2 function ve 0 view tanımı bulundu. Bunlar kaynak sayımlarıdır; canlı DB'de çalışan nesne kanıtı değildir. Function ve view alt sınırları karşılanmıyor. Definitions, Event Applications, Hall and Equipment Allocation, My Club ve Reports ekranları yok. Yedi ekran için 0 kabul, 5 ret, 1 kısmi, 1 doğrulanamadı.

Talep içinde sayılan 19 kontrol maddesinin denetim sonucu: 0 geçti, 7 kaldı, 9 kısmi, 3 doğrulanamadı. Bu payda resmi ödevdeki toplam gereksinim sayısı değildir. Sonuç **NOT READY**.

## 2. Kapsam ve yöntem

- Proje dosyaları, Git geçmişi, Flask route/template/repository, SQL şemaları, güvenlik betikleri, testler ve aşama raporları salt-okunur incelendi.
- Mevcut unittest, compileall ve node sözdizimi komutları çalıştırıldı.
- SQL Server'a yalnız sunucu sürümü ve Societas DB adını sorgulayan salt-okunur bağlantı denemesi yapıldı; bağlantı başarısız oldu.
- Kaynak sayımları, SQL'de açıkça adlandırılan nesneleri sayar; dinamik audit trigger üretimi canlı sayıya eklenmedi.
- Aşama raporlarındaki geçmiş PASS beyanları bu denetimde yeniden çalıştırılmış sonuç sayılmadı.
- .env ve yedek DB içerikleri açılmadı; rapora sır/kimlik bilgisi alınmadı.

## 3. Çalışma alanı ve ortam

| Alan | Bulgu |
|---|---|
| Depo kökü | D:\Projects\Sociates Clup Managament System |
| Dal / HEAD | main / 24efe0a — feat: complete A05-A09 implementation, Docker infra, docs, tests, and README |
| Git durumu | database/backups/ içinde izlenmeyen yerel DB dosyaları; uygulama kaynaklarında değişiklik yapılmadı |
| Python | .venv Python 3.14.5; README Python 3.13 hedefli |
| Paketler | Flask ve pyodbc mevcut; proje unittest kullanıyor, pytest yok |
| SQL aracı | sqlcmd ve SqlLocalDB.exe mevcut |
| SQL Server | (localdb)\MSSQLLocalDB bağlantısı timeout; sürüm/DB sorgulanamadı |
| Docker | Docker API named pipe erişimi reddedildi |
| Resmi kaynaklar | Database_Project_2026-2027.pdf, Societas_Proje_Gereksinimleri_ve_Asamalari.docx ve Aşama 1 Planı.txt bulunamadı |

## 4. Keşfedilen mimari

- Flask app factory: app/__init__.py. Blueprints: auth, participants, finance, collaborations, corporate_memory.
- Veri erişimi: app/repositories; pyodbc ile parametre bağlı stored procedure çağrıları.
- Şablonlar: login, participants, finance, collaborations, corporate_memory.
- SQL: database/schema, database/security, database/seed ve database/tests.
- Önemli route'lar: /login, /participants, /finance, /collaborations, /club-memory.
- Temiz DB kurulum kaynağı eksik görünüyor: Users/Roles ve Clubs/Memberships oluşturuluyor; Events, EventTypes, Halls, HallAllocations ve ekipman temel tablolarını oluşturan tam şema depoda yok. A07 migration sp_ReviewEvent ve sp_AllocateHall nesnelerine ALTER uyguluyor; ilk CREATE tanımları bu depoda bulunamadı.
- Böylece SQL dosyalarından boş DB'ye yeniden üretilebilir tam kurulum kanıtlanamıyor.

## 5. Gereksinim uygunluk matrisi

Resmi PDF yokluğu nedeniyle aşağıdaki matris yalnız denetim talebinde açıkça sayılan 19 maddeyi kapsar: 7 ekran, 6 K kuralı, 4 SQL nesne minimumu, 2 örnek veri eşiği. Sonuç: geçti 0, kaldı 7, kısmi 9, doğrulanamadı 3.

| ID | Gereksinim | Kanıt | Sonuç | Önem ve eylem |
|---|---|---|---|---|
| SCR-1 | Login | auth route/template var; canlı DB yok | Doğrulanamadı | SQL login ve rol akışını canlı doğrula |
| SCR-2 | Definitions: Club, Event Type, Hall, Equipment | Route/template yok | Kaldı | Yüksek: ekran ve CRUD ekle |
| SCR-3 | Event Applications | Route/template yok | Kaldı | Yüksek: başvuru ve inceleme akışı ekle |
| SCR-4 | Hall and Equipment Allocation | Ekran/API yok; SQL sadece var olan prosedürleri değiştiriyor | Kaldı | Yüksek: tahsis UI/API ve çakışma kontrolü |
| SCR-5 | Budget and Expense | /finance, template, API ve SQL prosedürleri var; canlı DB test yok | Kısmi | Yüksek: gerçek SQL testleri |
| SCR-6 | My Club | Kulüp ana ekranı yok | Kaldı | Yüksek: kulüp profili/üyelik ekranı |
| SCR-7 | Reports | Route/template/view yok; gerekli dört rapor yok | Kaldı | Yüksek: raporları ve çıktıları ekle |
| K5 | Aynı kulüpte aynı gün en çok iki onaylı event | A07 trigger ve prosedür değişikliği; geçmiş test raporu | Kısmi | Yüksek: canlı SQL ve UI/API bağlantısı |
| K6 | Aktif kulüp, aktif salon ve Start < End koşulu | Event trigger, CHECK ve prosedür değişikliği | Kısmi | Yüksek: canlı sınır testleri |
| K7 | Yıllık onaylı gider limiti; reddedilen hariç, onaylı/ödenmemiş dahil | Budget function, expense prosedürü ve trigger | Kısmi | Yüksek: canlı SQL/concurrency testi |
| K8 | Gider yalnız Approved event'e | Create prosedürü ve trigger | Kısmi | Yüksek: olumlu/olumsuz SQL testi |
| K9 | Katılımcı sayısı salon kapasitesini aşamaz | Participant prosedürü ve trigger | Kısmi | Yüksek: sınır ve yarış testi |
| K10 | Aynı kişi çakışan onaylı event'lere kaydolamaz | Prosedür/trigger, app lock ve overlap formülü | Kısmi | Yüksek: çakışma ve eşzamanlılık testi |
| DB-1 | En az 5 çalışan prosedür | 38 adlandırılmış prosedür tanımı; iki temel prosedür ALTER-only; canlı DB yok | Kısmi | Boş DB kur ve tek tek çalıştır |
| DB-2 | En az 4 çalışan trigger | 5 açık tanım; canlı DB yok | Kısmi | Metadata ve ihlal testleri |
| DB-3 | En az 3 çalışan function | 2 tanım bulundu | Kaldı | Üçüncü işlevsel function ekle/test et |
| DB-4 | En az 1 çalışan view | Tanım bulunmadı | Kaldı | Rapor amaçlı view ekle/test et |
| DATA-1 | Definition tablolarında ≥10 kayıt | Güncel DB sayımı yok | Doğrulanamadı | Gerçek tablo sayımlarını kaydet |
| DATA-2 | Transaction tablolarında ≥30 kayıt | Güncel DB sayımı yok | Doğrulanamadı | Tabloları sınıflandırıp sayımları al |

## 6. Öğrenciye özel K5–K10

Dokümante edilen son üç hane 097 için S=0+9+7=16 ve R=(16 mod 12)+1=5; K5–K10 seçimi aritmetik olarak tutarlı. Öğrenci değeri resmi rule card ile bağımsız doğrulanamadı.

Altı kuralın statik SQL desteği var. docs/ASAMA_07_KURAL_MATRISI.md ve docs/ASAMA_07_TEST_SONUCLARI.md geçmişte 9/9 live A07 testinin geçtiğini bildiriyor; bu denetimde testler SQL bağlantısı olmadığı için atlandı. Bu nedenle altı kural da KISMİ sayıldı, burada canlı doğrulanmış kural yok. K5/K6 için event review/tahsis UI/API yok; K7/K8 finans API'lerine, K9/K10 katılımcı API'lerine bağlanmış.

| Kural | SQL kaynak kanıtı | Uygulama bağlantısı | Dinamik sonuç |
|---|---|---|---|
| K5 | trg_Events_Enforce_A07; sp_ReviewEvent ALTER | Review route yok | Geçmiş concurrency PASS; bu denetimde atlandı |
| K6 | Event trigger, tarih CHECK, sp_AllocateHall/sp_ReviewEvent ALTER | Tahsis/event ekranı yok | Geçmiş test PASS; tekrar edilmedi |
| K7 | fn_ClubAvailableBudget, expense/budget trigger ve karar prosedürü | Finance API | Geçmiş canlı test; tekrar edilmedi |
| K8 | usp_ExpenseRequest_Create ve trigger | Finance API | Geçmiş test; tekrar edilmedi |
| K9 | Participant prosedürü ve capacity trigger | Katılımcı API | Geçmiş yarış testi; tekrar edilmedi |
| K10 | Participant trigger/procedure, overlap koşulu ve app lock | Katılımcı API | Geçmiş yarış testi; tekrar edilmedi |

## 7. Veritabanı şeması ve bütünlük

Kaynakta kullanıcı/rol, kulüp/üyelik, katılımcı, bütçe/gider/ödeme, iş birliği, kurumsal hafıza ve audit tabloları; PK/FK, CHECK, UNIQUE ve indeks örnekleri bulundu. Finans şeması event-club ve budget-club ilişkileri için bileşik referanslar içeriyor.

Canlı metadata alınamadığı için kolon türleri/nullability, gerçek constraint durumu, duplicate/orphan kayıtlar, indeksler, tabloların cardinatity ve seed miktarları doğrulanamadı. Tüm betiklerin sıralı, boş DB'de çalıştığı test edilmedi. Resource temel şeması bulunmadığından ekipman miktarı/arıza miktarı ve salon çakışması kuralları tam değerlendirilemiyor.

Finans dokümanı kalan bütçeyi yıllık tahsis eksi Approved giderler olarak tarif ediyor; ödemeler ayrıca izleniyor. Bu model, onaylanmış fakat ödenmemiş giderin bütçeyi tüketmesi kuralıyla tutarlı görünüyor; canlı sonuç doğrulanmadı.

## 8. SQL nesne envanteri

| Tür | Kaynakta sayı | Örnekler | Çalışma kanıtı |
|---|---:|---|---|
| Stored procedure | 38 | usp_ClubBudget_*, usp_ExpenseRequest_*, usp_EventParticipant_*, usp_Collaboration_*, usp_A09_*, usp_Audit_* | Canlı çalıştırılmadı |
| Trigger | 5 | trg_Events_Enforce_A07, trg_ExpenseRequests_Enforce_A07, trg_ClubBudgets_Enforce_A07, trg_EventParticipants_Enforce_A07, trg_CollaborationTasks_RequireAcceptedClub | Canlı doğrulanmadı |
| Function | 2 | fn_ClubAvailableBudget, fn_AuditHmacSha256 | Canlı doğrulanmadı; minimum 3 değil |
| View | 0 | Bulunamadı | Minimum 1 değil |

Audit SQL betiği tablo listesi üzerinde dinamik trigger üretir; canlı katalog olmadan üretilen triggerlar sayılmadı. sp_ReviewEvent ve sp_AllocateHall depoda CREATE değil ALTER olarak bulunuyor. Nesneleri tek tek demo etme kanıtı yok.

## 9. İş kuralları, transaction ve concurrency

K5–K10 statik SQL eşlemesi Bölüm 6'dadır. Finans ve collaboration prosedürlerinde transaction, XACT_ABORT, kilit/idempotency; audit kodunda signed session context bulunuyor. SQL Server sürümünde, gerçek izinlerle ve concurrency altında doğru çalıştıkları bu denetimde doğrulanmadı.

Hall overlap, equipment availability/out-of-service miktarı, event submission lead time, cancellation sonrası kaynak iadesi ve resmi rapor formülleri için kanıt yetersiz. İş kurallarının tamamının veritabanı seviyesinde uygulandığına ilişkin genel kabul verilemez.

## 10. Örnek veri

Gerçek kayıt sayıları alınamadı. docs/ASAMA_07_TEST_SONUCLARI.md içindeki Events=7, Users=2, Clubs=1, HallAllocations=2, EventParticipants=0 değerleri 27.11.2026 tarihli sınırlı geçmiş snapshot'tır; güncel sayım değildir ve 10/30 eşiğini değerlendirmez. Yedek .bak/.mdf/.ldf dosyaları açılmadı.

## 11. Backend ve güvenlik

Statik olumlu bulgular: secret key yoksa app açılmıyor; HttpOnly/SameSite session ayarları, CSRF kontrolü, session actor kimliği, parametreli pyodbc çağrıları ve sanitize hata eşlemesi var. Auth repository parola hash doğrulama yolu içeriyor. Kurumsal hafıza dosyaları boyut ve içerik imzası kontrolü ile UUID isim kullanıyor.

Gerçek rol izinleri ve başka kullanıcı/kulüp erişim denemeleri bu audit'te çalıştırılmadı. Secure cookie yalnız SOCIETAS_COOKIE_SECURE=1 ise açılır; prod konfigürasyonu doğrulanmadı. README bazı eski kullanıcı hash formatlarının login'i bozabileceğini söylüyor; gerçek hesap verisi incelenmedi. Mock auth/API testleri DB authorization yerine geçmez.

## 12. Yedi ekran kabulü

| Ekran | Bulgular | Sonuç |
|---|---|---|
| Login | Route/template var, canlı SQL login yok | Doğrulanamadı |
| Definitions | Yok | Reddedildi |
| Event Applications | Yok | Reddedildi |
| Hall and Equipment Allocation | UI/API yok | Reddedildi |
| Budget and Expense | Sayfa/API/SQL var, live DB doğrulaması yok | Kısmi |
| My Club | Ana ekran yok | Reddedildi |
| Reports | Ekran/çıktılar yok | Reddedildi |

Özet: kabul 0, red 5, kısmi 1, doğrulanamadı 1. Tarayıcı E2E çalıştırılmadı.

## 13. Altı ek özellik

| Özellik | Durum | Sınır |
|---|---|---|
| Kulüpler arası iş birliği | Kısmi | Kod ve mock test var; live DB tekrar edilmedi |
| Kurumsal hafıza/devir | Kısmi | API/SQL/UI var; A09 live test atlandı |
| Audit trail | Kısmi | Hook ve SQL kodu var; DB trigger/izin doğrulanmadı |
| Bütçe ve harcama kontrolü | Kısmi | Kod var; gerçek SQL/concurrency tekrar edilmedi |
| Kaynak availability/çakışma | Kısmi | K5/K9/K10 SQL desteği; UI/resource baseline ve canlı test yok |
| Etkinlik performans raporu | Eksik | Reports modülü bulunamadı |

Özet: tam doğrulanmış 0, kısmi 5, eksik 1. Bu geliştirmeler zorunlu ekran veya nesne minimumlarının yerine geçmez.

## 14. Test çalıştırma sonuçları

| Komut/kontrol | Sonuç | Kapsam |
|---|---|---|
| .venv\Scripts\python.exe -m unittest discover -s tests -v | Exit 0; 68 toplam, 55 geçti, 13 atlandı, 0 başarısız | 13 live SQL test opt-in ve altyapı koşuluyla atlandı; kalanlar ağırlıkla API/unit/mock |
| .venv\Scripts\python.exe -m compileall -q app tests | PASS | Syntax/compile, DB davranışı değil |
| node --check app/static/js/{collaborations,corporate_memory,finance,participants}.js | 4 PASS | JavaScript syntax, browser akışı değil |
| sqlcmd LocalDB sürüm/DB sorgusu | Timeout | Metadata yok |
| docker ps | Docker API erişim reddi | Container test mümkün değil |

Test toplamı: 55 geçti, 0 başarısız, 13 atlandı. SQL integration, browser E2E ve concurrency bu çalıştırmada doğrulanmadı. Mock testleri SQL Server uyumluluğu kanıtı değildir.

## 15. Git ve geçmiş

Dal main, HEAD 24efe0a; önceki commitler 31bc9e8 ve 0f7b781. Git status database/backups/ izlenmeyen dizinini gösteriyor. .bak ignore edilmiş; MDF/LDF için açık ignore kuralı yok. Commit/push/reset yapılmadı. Commit mesajları ve raporlar ilerleme kanıtı, çalışan uygulama kanıtı değildir.

## 16. Dokümantasyon ve teslim

Mevcut: README, requirements, Docker setup, DB security notları, A05–A09 rapor/kullanım dosyaları, ERD_Asama01.md ve ERD_Asama06.md, K5–K10 matrisi/test raporu.

Eksik veya doğrulanmayan: resmi assignment/plan kaynakları, Benioku.txt, güncel bütüncül proje raporu/ERD, tam başlangıç SQL kurulumu, 7 ekran-kural-nesne eşlemesi, canlı test kanıtları, tüm roller için kurulum/test hesap talimatı, resmi SQL Server sürüm uyumu ve teslim paket kontrolü. README Python 3.13 hedeflerken denetim venv'i Python 3.14.5.

## 17. Bulgular

### HIGH H-01 — Beş zorunlu ekran eksik
- Gereksinim: Definitions, Event Applications, Hall/Equipment Allocation, My Club, Reports.
- Kanıt: app/__init__.py yalnız mevcut modül sayfalarını kaydediyor; app/templates içinde beş template var.
- Üretim: Route ve template dosyalarını kontrol et; beş ekran yok.
- Beklenen/gerçek: Yedi ekran / beş ekran yok.
- Muhtemel neden: A05–A10 modülleri ana yönetim akışlarından önce geliştirilmiş olabilir (çıkarım).
- Öneri: Beş ekran ve gerçek DB akışlarını tamamla.
- Regresyon: Her rol için erişim, CRUD, boş/hatalı veri ve DB etkisini test et.

### HIGH H-02 — View ve function minimumları eksik
- Gereksinim: ≥1 çalışan view, ≥3 çalışan function.
- Kanıt: SQL kaynaklarında 0 view, 2 function.
- Üretim: SQL dosyalarında nesne tanımlarını ara.
- Beklenen/gerçek: Minimumlar 1/3; kaynak sayısı 0/2.
- Muhtemel neden: Rapor gereksinimi DB nesnesine bağlanmamış olabilir (çıkarım).
- Öneri: Rapor view'i ve üçüncü işlevsel function ekle.
- Regresyon: SQL Server'da tekil yürütme ve sınır testleri.

### HIGH H-03 — Temiz kurulum için temel SQL eksik
- Gereksinim: Veritabanı kurulumu/teslimi.
- Kanıt: Temel kullanıcı/kulüp şemaları var; Events/Halls/EventTypes/HallAllocations baseline yok; A07 iki mevcut procedure ALTER ediyor.
- Üretim: SQL dosyalarından boş DB kurulum sırasını izle.
- Beklenen/gerçek: Baştan kurulum / kaynak eksik.
- Muhtemel neden: Geliştirme önceden var olan harici DB'ye dayanmış olabilir (çıkarım).
- Öneri: Sıralı idempotent baseline ve migration seti teslim et.
- Regresyon: Disposable boş SQL Server DB'sinde tüm kurulum.

### HIGH H-04 — Canlı SQL ve veri eşikleri doğrulanamadı
- Gereksinim: Gerçek SQL Server, nesne yürütme, örnek veri sayıları.
- Kanıt: LocalDB timeout, Docker erişim reddi, 13 live test atlandı.
- Gerçek/beklenen: Kanıt yok / gerçek SQL Server kanıtı gerekli.
- Öneri: Erişilebilir disposable DB'de live test, metadata ve sayımları çalıştır.
- Regresyon: K5–K10, finance, A08/A09/A10 ve izin testleri.

### MEDIUM M-01 — Resmi kaynak dokümanları ve Benioku yok
- Kanıt: Üç kaynak dokümanı ve Benioku.txt bulunamadı; aşama raporları mevcut.
- Etki: Tam resmi gereksinim ve rule card eşlemesi yapılamıyor.
- Öneri: Kaynak belgeler ve güncel ana rapor/ERD/kurulum kılavuzu ekle.
- Regresyon: Sayfa/bölüm referanslı traceability matrisini tekrar oluştur.

### MEDIUM M-02 — Örnek veri sayıları bilinmiyor
- Kanıt: DB erişimi yok; eski snapshot güncel değil.
- Etki: Definition ≥10 ve transaction ≥30 kabul edilemiyor.
- Öneri: Tabloları sınıflandırıp güncel SQL COUNT çıktısı kaydet.
- Regresyon: Seed sonrası sayı assertion'ları.

### INFO I-01 — Yerel DB dosyaları Git dışında
- Kanıt: database/backups/ untracked; .bak ignore, MDF/LDF ignore kuralı yok.
- Etki: Yerel DB dosyaları yanlışlıkla stage edilebilir.
- Öneri: Ignore politikasını belirle; mevcut dosyaları silme.
- Regresyon: git status --untracked-files=all ve git check-ignore.

## 18. Eksik/doğrulanmayan alanlar

Resmi PDF ve tam gereksinim listesi; resmi öğrenci rule card; canlı DB metadata/izinler/nesne yürütmesi; gerçek veri eşikleri; beş eksik ekran ve Reports; temiz DB kurulum; SQL Server 2016+ uyumluluk; audit izinleri; gerçek kullanıcı/kulüp izolasyonu; browser E2E.

## 19. Düzeltme yol haritası

1. Resmi PDF, proje planı, rule card ve DB baseline kaynaklarını temin et; tam matris çıkar.
2. Boş SQL Server kurulumunu depodan tekrarlanabilir hale getir.
3. Beş eksik zorunlu ekranı resmi kabul şartlarına göre tamamla.
4. Bir view ve üçüncü function ekle; prosedür/trigger/function/view nesnelerini tek tek DB'de göster.
5. K5–K10, bütçe, kapasite, overlap, cancellation, yetki ve concurrency live testlerini disposable DB'de çalıştır.
6. Definition/transaction tablolarını sınıflandır; 10/30 gerçek sayımlarını kanıtla.
7. Rapor, ERD, Benioku, kurulum, rol erişimi ve paket teslim kontrolünü bitir.

## 20. Nihai karar ve metrikler

**NOT READY.** Karar zorunlu ekran ve SQL nesne açıklarına dayanır; yalnız altyapı erişimsizliğine dayanmıyor.

| Metrik | Sonuç | Payda/yöntem |
|---|---|---|
| Talepte açıkça listelenen zorunlu kontroller | Geçti 0; kaldı 7; kısmi 9; doğrulanamadı 3 | 19: 7 ekran + 6 kural + 4 SQL minimumu + 2 veri eşiği; resmi PDF'nin tam paydası değildir |
| Yedi ekran | Kabul 0; ret 5; kısmi 1; doğrulanamadı 1 | Talepteki yedi ekran |
| K5–K10 | Geçti 0; kısmi 6 | SQL statik mevcut; bu denetimde live test yok |
| SQL nesne kaynak sayısı | 38 procedure; 5 trigger; 2 function; 0 view | Açık SQL kaynak tanımları; canlı metadata değil |
| Çalıştığı canlı kanıtlanan SQL nesnesi | 0 | SQL Server erişimi/tekil yürütme yok |
| Test | 55 geçti; 0 başarısız; 13 atlandı | 68 unittest |
| Altı ek özellik | Tam doğrulanmış 0; kısmi 5; eksik 1 | Talepte listelenen 6 özellik |

**Önerilen sonraki adım:** Resmi belgeleri ve erişilebilir disposable SQL Server ortamını temin edip, önce temiz kurulum ve canlı test kanıtlarını tamamlayın; ardından beş eksik ekranı ve iki eksik SQL nesne türünü kapatın.

