# Aşama 12 — Flask backend

## Yapılandırma ve çalıştırma

Uygulama `app:create_app()` fabrikasını kullanır. Depo kökündeki `.env` dosyası `python-dotenv` ile yüklenir; gizli değerleri `.env` içine koyun ve bu dosyayı Git'e eklemeyin. En az `SOCIETAS_SECRET_KEY` (audit imzalama için en az 32 bayt) ve `SOCIETAS_DB_CONNECTION` (uygulama veritabanı kimliğiyle ODBC bağlantı dizesi) gerekir. `.env.example` yalnızca Compose örneklerini içerir; yerel SQL Server bağlantı dizesi `scripts/run_app.ps1` tarafından DPAPI korumalı kimlik bilgisinden kurulur.

```powershell
.\.venv\Scripts\python.exe -m flask --app app:create_app run
```

`/` ve `/health` uygulama sürecinin durumunu bildirir. `/health/db`, `SELECT 1` ile veritabanını sınar; bağlantı yoksa hassas ayrıntı göstermeden 503 döndürür.

## Backend sınırları

Routes doğrulama ve HTTP yanıtlarını, repositories parametreli sorgu/prosedür çağrılarını ve bağlantı yaşam döngüsünü yönetir. Mevcut kulüp, etkinlik, salon, ekipman, katılımcı ve finans API'leri A01–A10 SQL nesnelerini kullanır. Raporlama API'si A11 prosedürlerini çağırır. Aktör kimliği yalnızca oturumdan alınır; DB bağlantı factory'si A10 imzalı session context'ini kurar. Aşama 13 kimlik/yetki kapsamı burada tamamlanmış sayılmaz.

## Rapor endpoint'leri

Tüm endpoint'ler `GET /api/reports/<report>` ve oturum gerektirir. Yanıt `{ "report": "...", "rows": [...] }`; hatalı filtre 400, bulunmayan rapor 404, iş kuralı reddi ilgili SQL koduna göre 400/403/409, DB erişim hatası 503 döndürür.

| Rapor | İsteğe bağlı sorgu parametreleri | SQL Server nesnesi |
| --- | --- | --- |
| `hall-usage` | `from`, `to` (ISO yerel datetime); `hallId`; `eventStatus`; `allocationStatus` | `dbo.usp_Report_HallUsage` |
| `club-events` | `from`, `to`; `clubId`; `eventTypeId`; `eventStatus` | `dbo.usp_Report_ClubEvents` |
| `budget-expenses` | `clubId`; `academicYear` (`YYYY-YYYY`) | `dbo.usp_Report_BudgetExpenses` |
| `equipment-usage` | `from`, `to`; `equipmentId`; `allocationStatus`; `includeUnused` (`true`/`false`) | `dbo.usp_Report_EquipmentUsage` |

Örnek: `GET /api/reports/club-events?from=2026-09-01T00:00:00&to=2027-01-01T00:00:00&clubId=4`.

## Mevcut API yüzeyi

Kulüp/etkinlik/tahsis: `/api/clubs`, `/api/event-types`, `/api/events`, `/api/resources/{halls,equipment,allocations}`. Katılımcılar: `/api/events/<id>/participants`. Finans: `/api/finance/{budgets,expenses,payments}`. İş birlikleri: `/api/collaborations`. Kurumsal hafıza: `/api/memory`. Bu rotaların her biri mevcut tablo/prosedür izin ve iş kurallarına bağlıdır; endpoint varlığı belirli SQL Server örneğinin hazır olduğunu tek başına doğrulamaz. Mutasyonlar oturumdaki CSRF token'ını `X-CSRF-Token` başlığıyla ister.

## Test ve doğrulama sınırları

Mock ve yapısal regresyon testleri: `python -m unittest discover -s tests -v`. Gerçek SQL Server testleri mevcut aşama testlerinde opt-in olarak ayrıdır ve test veritabanı/fixture önkoşulu ister. `/health/db` yalnızca bağlantı ve basit sorguyu kanıtlar; iş kimliğiyle rapor prosedürü kabul testinin yerini tutmaz.

Bu çalışma ortamında Docker API ve Windows ODBC sürücüsü erişilebilir değilse gerçek SQL Server bağlantısı doğrulanmış kabul edilmez. Aşama 11 teslim notlarında rapor prosedürlerinin app identity ile uçtan uca Flask çağrısı daha önce engelli olarak kayıtlıdır; bu adım için aynı test DB kimliği ve fixture'ları ayrıca sağlanmalıdır.
