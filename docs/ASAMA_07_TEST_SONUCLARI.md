# Aşama 07 — Test Sonuçları

Ortam: Windows, Python 3.13 venv, pyodbc 5.5.0, ODBC Driver 18; SQL Server LocalDB 2025 (17.0.4025.3), `Societas` compatibility level 170. Canlı SQL testlerinde `SOCIETAS_RUN_SQLSERVER_TESTS=1` kullanıldı. Test fixture’ları `CODEX_A07_<UUID>` etiketiyle oluşturuldu ve teardown ile silindi. A06 SQL fixture’ları kendi sabit etiketiyle kuruldu/temizlendi.

| Test ID | Kural | Senaryo | Beklenen | Gerçek | Sonuç | Açıklama |
|---|---|---|---|---|---|---|
| A07-K5-01 | K5 | Aynı kulüpte ilk iki aynı-gün onayı; üçüncü; başka gün ve kulüp; iptal edilen etkinliğin yeri | İlk iki geçer, üçüncü 52701; başka gün/kulüp geçer; iptal sonrası slot açılır | Doğrulandı | PASS | `test_k5_daily_two_event_limit_cancelled_slot_and_scope` |
| A07-K5-02 | K5 | Bir onaylı etkinlik varken iki eşzamanlı son-slot onayı | Tam bir onay; toplam aynı günde 2 | Doğrulandı | PASS | İki bağımsız SQL bağlantısı, `test_k5_concurrent_last_approval_serializes` |
| A07-K6-01 | K6 | Geçerli tahsis; pasif kulüp; tahsissiz event; pasif salon; geçersiz zaman | Geçerli onay; diğerleri reddedilir | Doğrulandı | PASS | `test_k6_requires_active_club_hall_and_valid_time`; invalid range `CK_Events_DateRange` ile reddedildi |
| A07-K7-01 | K7 | 600+400 TL onay, 0,01 TL aşım, doğrudan UPDATE bypass denemesi, bütçeyi azaltma | Tam eşitlik kabul; aşım 52011/52710; bütçe altına düşürme 52711; başarısız satır Pending | Doğrulandı | PASS | `test_k7_exact_budget_rejection_rejected_spend_and_rollback` |
| A07-K7-02 | K7 | 1.000 TL reddedilmiş gider ve 1.000 TL ödemesiz onaylı gider | Reddedilen sayılmaz; ödemesiz onaylı gider kullanılabilir tutarı tüketir | Doğrulandı | PASS | `test_k7_rejected_spend_excluded_and_unpaid_approval_consumes_budget` |
| A07-K8-01 | K8 | Draft, Submitted, Rejected, Cancelled, Approved ve bulunmayan etkinlik; doğrudan INSERT denemesi | Yalnızca Approved geçer; diğerleri 52720/52006; doğrudan yazımda satır kalmaz | Doğrulandı | PASS | `test_k8_only_approved_events_accept_expenses` |
| A07-K9-01 | K9 | Kapasite 2; ilk koltuk, son koltuk, kapasite üstü, iptal sonrası yer, salonu kaldırılmış event | İlk iki geçer, üçüncü 52731; iptal sonrası kayıt geçer; salonsuz kayıt 52730 | Doğrulandı | PASS | `test_k9_capacity_boundary_cancelled_slot_and_concurrency` |
| A07-K9-02 | K9 | Kapasite 1 olan etkinliğin son yerine iki farklı kullanıcı eşzamanlı kayıt | Tek kayıt ve bir 52731; toplam 1 | Doğrulandı | PASS | Aynı test, iki SQL bağlantısı |
| A07-K10-01 | K10 | Kısmi ve kapsanan çakışma; eşit bitiş/başlangıç; eşit başlangıç; iptal; mükerrer; farklı kullanıcı | Çakışan aynı kullanıcı reddedilir; ardışık ve farklı kullanıcı geçer; iptal yeri açar; duplicate reddedilir | Doğrulandı | PASS | `test_k10_partial_nested_boundaries_cancellation_duplicates_and_users` |
| A07-K10-02 | K10 | Aynı kullanıcının iki çakışan Approved event'e eşzamanlı kaydı | Tam bir aktif kayıt; diğeri 52740 | Doğrulandı | PASS | `test_k10_concurrent_overlapping_registrations_serialize`, iki SQL bağlantısı |
| A07-API-01 | K7/K8 | Flask finans endpoint'inde 52720 iş kuralı mesajı | Güvenli mesaj ve HTTP 409 | Doğrulandı | PASS | `test_a07_event_rule_error_is_a_conflict_with_safe_message` |
| A07-API-02 | K9/K10 | Flask participant endpoint'inde 52740 iş kuralı mesajı | Güvenli mesaj ve HTTP 409 | Doğrulandı | PASS | `test_a07_overlap_error_is_a_conflict_with_safe_message` |
| A06-API-01 | A06 regresyon | Gerçek SQL login, bütçe, gider taslağı, yetkisiz rol, gönderme/onay, ödeme ve overbudget | Uygun API sonuçları; aşım reddi; test kayıtları temizlenir | Doğrulandı | PASS | `test_finance_live_sqlserver.py`, 1 test geçti |
| A06-SQL-01 | A06 regresyon | Budget, status, constraints, partial payment, replay/idempotency, aşım ve rollback | SQL assertion'ları geçer | Doğrulandı | PASS | `06_verify_finance.sql`, `06_verify_draft_and_overrun.sql`, `06_verify_finance_checks.sql` exit 0 |
| A06-CON-01 | K7 regresyon | Paralel farklı gider onayları | Bütçe aşımı olmadan tek uygun onay | Doğrulandı | PASS | `06_approve_concurrent_a/b.sql` ve `06_assert_concurrency.sql` |
| A06-CON-02 | A06 regresyon | Paralel kısmi ödemeler | Gider tutarı aşılmaz | Doğrulandı | PASS | `06_pay_concurrent_a/b.sql` ve assertion |
| A06-CON-03 | A06 regresyon | Aynı idempotency key ile paralel ödeme | Tek kayıt | Doğrulandı | PASS | `06_pay_same_key_concurrent_a/b.sql` ve assertion |
| A05-SQL-01 | A05 regresyon | Kayıt, FK, UNIQUE, CHECK ve index | 7 doğrulama PASS, transaction rollback | Doğrulandı | PASS | `05_verify_event_participants.sql` |

## Genel test komutlarının özeti

- Önceki standart suite snapshot'ı: 30 test bulundu, 20 PASS, 10 SKIP, 0 FAIL. Bu snapshot superseded edildi; en güncel 2026-11-27 toplu kapanış sonucu aşağıdadır: 32 bulundu, 22 PASS, 10 SKIP, 0 FAIL.
- Opt-in A07 canlı test: 9/9 PASS.
- Opt-in A06 canlı API testi: 1/1 PASS.
- `python -m compileall -q app tests`: PASS.
- `node --check app/static/js/finance.js` ve `node --check app/static/js/participants.js`: PASS.
- `git diff --check`: PASS.

## Son kabul turu — 2026-11-27

- Ayrı A05 Python paketi `test_participants.py`: 7/7 PASS. Ayrı A06 HTTP/API paketi `test_finance.py`: 13/13 PASS.
- Son canlı A07 paketi: 9/9 PASS (K5–K10, eşzamanlı son slot/onay ve 409 API error mapping).
- Son canlı A06 Flask/SQL API paketi: 1/1 PASS. Gerçek Chrome E2E, aynı LocalDB'deki `SocietasAppLogin` SQL login ve DPAPI-backed app runner ile tamamlandı. Browser case tablosu, hatalar/kök neden ve kullanıcıya görünen sonuçlar [A06 kapanış raporunda](asama06-butce-finans.md).
- Gerçek A05 SQL betiği `05_verify_event_participants.sql`: 7/7 doğrulama PASS. A06 finans SQL betikleri `06_verify_finance.sql`, `06_verify_draft_and_overrun.sql`, `06_verify_finance_checks.sql`: PASS; üç ayrı SQL concurrency çifti ve `06_assert_concurrency.sql`: PASS.
- Browser double-click ödeme kontrolünde `ExpenseType='Double click payment E2E'` için DB'de 1 gider ve 1 ödeme sayıldı; aynı etikete ait fixture cleanup sonrasında bütçe/gider/ödeme/katılımcı kayıtları 0, önceki sayımlar Events=7, Users=2, Clubs=1, HallAllocations=2 olarak kaldı.
- Least-privilege SQL login, login identity, required EXECUTE/SELECT, direct DML/DDL rejection ve admin izinlerinin korunduğu [güvenlik raporunda](VERITABANI_UYGULAMA_HESABI_GUVENLIK.md) belgelendi.
- `compileall`, iki JavaScript `node --check`, `git diff --check`: PASS. Browser console error/warning: 0.
- Birleştirilmiş canlı/standart sınıflandırma: PASS 20 standard Python + 7 A05 SQL assertions + 3 A06 SQL verification scripts + 3 A06 concurrency pairs and assertion + 1 A06 live API + 9 A07 live SQL. SKIP 10 only in default opt-in-disabled suite; FAIL 0.

## Tekrarlama komutları

Migration (önce uygun backup alın):

```powershell
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -d Societas -b -i database/schema/07_personal_rules_k5_k10.sql
```

A07 test fixture'larını test sınıfı oluşturur ve teardown ile temizler. Yerel SQL Server bağlantısı erişilebilirken:

```powershell
$env:SOCIETAS_RUN_SQLSERVER_TESTS = '1'
$env:SOCIETAS_DB_CONNECTION = 'DRIVER={ODBC Driver 18 for SQL Server};SERVER=(localdb)\MSSQLLocalDB;DATABASE=Societas;Trusted_Connection=yes;Encrypt=no;'
.\.venv\Scripts\python.exe -m unittest discover -s tests -p test_asama07_live_sqlserver.py -v
```

A06 live API regresyonu için ayrıca `database/tests/06_setup_finance_test_data.sql` çalıştırılmalı, ardından `test_finance_live_sqlserver.py` koşturulmalı ve sonunda `06_cleanup_finance_test_data.sql` çalıştırılmalıdır. Bu dosyalar yalnızca `CODEX_A06_20261125` etiketli test kayıtlarını kullanır.

## Hata düzeltme döngüsünde bulunanlar

1. `sp_AllocateHall` eski kuralıyla yalnızca Approved event alıyordu; K6 için salon onaydan önce gerekli olduğundan Submitted event'e de tahsis kabul edecek şekilde değiştirildi.
2. İlk canlı test fixture INSERT'i `Events` tablosunda trigger varken `OUTPUT` kullanıyordu; SQL Server 334 verdi. Fixture, etiketli `Title` ile insert sonrası ID sorgulayacak şekilde düzeltildi.
3. Gerçek ODBC oturumunda filtered `HallAllocations` index'i için gerekli SET option eksikti; SQL Server 1934 verdi. `connect()` gereken ANSI/QUOTED_IDENTIFIER seçeneklerini açıp `NUMERIC_ROUNDABORT` kapatıyor.
4. İlk A07 fixture teardown'ı ortak test kaynaklarını her testten sonra siliyordu; cleanup event kayıtları ile sınırlanıp ortak kaynaklar class sonunda temizlenecek şekilde ayrıldı.
5. Fake Flask repository testinde `create_expense` enjekte edilen hatayı yükseltmiyordu; davranış düzeltilince API error mapping testi geçti.

## Toplu A06 kapanış ve A08 geçiş öncesi yeniden doğrulama — 2026-11-27

### Çalıştırılan sonuçlar

- Standart birleşik suite: `python -m unittest discover -s tests -v` — **32 bulundu; 22 PASS, 10 SKIP, 0 FAIL**. Atlananlar sadece opt-in A06/A07 canlı SQL testleri; canlı karşılıkları ayrı koşturuldu.
- A05: `test_participants.py` **7/7 PASS**; `05_verify_event_participants.sql` **7/7 PASS** ve transaction rollback.
- A06: `test_finance.py` **13/13 PASS**; `test_finance_live_sqlserver.py` **1/1 PASS**. Canlı API testinde JSON gövdeleri ve response status'ları yazdırıldı; partial 50 TL sonrası overpay 60 TL `400` döndürdü, yalnızca tek 50 TL kayıt kaldı.
- A06 SQL: `06_verify_finance.sql`, `06_verify_draft_and_overrun.sql`, `06_verify_finance_checks.sql` PASS; approval, partial-payment ve aynı idempotency-key olmak üzere üç concurrency çifti ve `06_assert_concurrency.sql` PASS.
- A07: `test_asama07_live_sqlserver.py` **9/9 PASS**, K5–K10 pozitif/negatif/boundary/concurrency senaryoları.
- Yeni DB bağlantı fail-closed testleri: `test_db_connection.py` **2/2 PASS**.
- Gerçek 5057/Chrome E2E access log status'ları: anonim `/finance` 302 → login 200; budget POST 201; temsilci expense POST 201; temsilci approve 403; finance approve 200; payment POST 201; kalan tutarı aşan payment POST 400. Hata JSON/UI metinleri doğru, browser console `error`/`warn` boş.
- `compileall`, finans/katılımcı JS `node --check`, `git diff --check`: PASS.

### Veri, SQL ortamı ve cleanup

- 5057 E2E uygulama süreci `scripts/run_app.ps1 -Port 5057` ile başlatıldı. SQL login `SocietasAppLogin` ve `SocietasAppRole` kullanıldı; canlı browser bütçe/gider/onay/ödeme mutasyonları bu principal altında çalıştı.
- Test sonrası DB query: `ExpenseRequestID=171`, 100 TL, Approved; `PaymentID=78`, 50 TL; bütçe 10.000 TL, kullanılabilir 9.900 TL. Fazla ödeme hatası ikinci satır oluşturmadı.
- Tagged fixture cleanup sonrası `ClubBudgets=0`, `ExpenseRequests=0`, `Payments=0`, `EventParticipants=0`; baseline `Events=7`, `Users=2`, `Clubs=1`, `HallAllocations=2` korundu.
- LocalDB: SQL Server 2025, 17.0.4025.3, compatibility 170. Makinedeki default instance SQL Server 2022 (16.0.1220.3) fakat `Societas` orada yok. SQL Server 2016 runtime bulunmadı; hedef sürüm testi **BLOCKED**.

### Hata/yürütme sırası notu

İlk manuel A06 SQL tekrarında `06_assert_concurrency.sql`, `06_verify_draft_and_overrun.sql` sonrasında koşturuldu. Bu sıra, draft onayının 1.000 TL bütçe tüketmesi nedeniyle assert'in 20.000 TL kullanılabilir bakiye beklentisini 19.000 TL yaptı ve bir sıra kaynaklı hata verdi. A06 tagged fixture seti temizlenip tüm SQL paketi sıfırdan doğru sırayla çalıştırıldı: concurrency assert önce, draft/overrun sonrasında; nihai koşuda tüm assertion'lar PASS. Ürün/SQL kuralı değişikliği gerekmedi.

### A08 geçiş

- Teknik A06 kapanış, A05/A07 regresyonları ve minimum DB principal kriterleri PASS.
- A08 geçişi **KOŞULLU** kalır: bir mevcut hesap hash'i Werkzeug biçiminde değil (salt-okunur sayım 2 kullanıcıdan 1 unsupported), ve hedef SQL Server 2016 runtime yok. Hesap sahipliği/parola yenilemesi bu çalışmada değiştirilmedi.

## Veri koruma kanıtı

Test sonrası sayımlar: `ClubBudgets=0`, `ExpenseRequests=0`, `Payments=0`; önceki kayıt sayıları `Events=7`, `Users=2`, `Clubs=1`, `HallAllocations=2`, `EventParticipants=0`. Pre-A07 yedeği `RESTORE VERIFYONLY ... WITH CHECKSUM` ile geçerli doğrulandı.
