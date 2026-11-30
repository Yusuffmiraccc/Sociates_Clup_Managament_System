# Aşama 09 — Kurumsal Hafıza Kullanım Kılavuzu

## Kurulum

1. Önce `Societas` için migration öncesi yedek alıp `RESTORE VERIFYONLY WITH CHECKSUM` ile doğrulayın.
2. Docker Compose `.env` dosyasında mevcut SQL bağlantısı ve Flask anahtarı için gerçek, güçlü değerler olmalıdır. `.env` dosyasını repoya eklemeyin veya komut çıktısına yazdırmayın.
3. A09 şemasını SQL Server'da uygulayın:

```powershell
docker cp .\database\schema\09_corporate_memory.sql <db-container>:/tmp/09_corporate_memory.sql
docker exec <db-container> bash -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -d Societas -i /tmp/09_corporate_memory.sql'
docker cp .\database\security\09_corporate_memory_app_permissions.sql <db-container>:/tmp/09_corporate_memory_app_permissions.sql
docker exec <db-container> bash -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -d Societas -i /tmp/09_corporate_memory_app_permissions.sql'
```

4. Metadata/izin kontrolü için `database/tests/09_verify_corporate_memory.sql` çalıştırın.
5. Uygulamayı yeniden derleyip başlatın: `docker compose build web; docker compose up -d web`. DB named volume'ünü silmeyin. Compose `societas-documents` adlı ayrı volume'ü web içinde `/var/lib/societas/documents` yoluna bağlar.
6. Web health ve login ekranını doğrulayın. Uygulama dosyalarını `SOCIETAS_DOCUMENT_STORAGE_PATH` belirler; Docker dışında varsayılan `instance/club_documents` olur.

## Yetki modeli

- `/club-memory` ve `/api/memory/*` giriş gerektirir; değişiklik yapan isteklerde mevcut CSRF token gerekir.
- Listeleme için oturumdaki kullanıcı ilgili kulübün aktif üyesi olmalıdır.
- Belge/karar/görev/devir yazma ve devir işlemleri SQL prosedüründe aktif `Club Representative` rolü ve `MembershipType='Representative'` ile doğrulanır.
- Actor kullanıcı kimliği session'dan alınır; payload içindeki kullanıcı/rol/sahiplik bilgisi güvenilir değildir.
- Belge indirme prosedürü her çağrıda tekrar aktif kulüp üyeliğini denetler.
- Runtime `SocietasAppRole` A09 tablolarına doğrudan SELECT/INSERT/UPDATE/DELETE almaz; gerekli prosedürleri EXECUTE eder.

## Belgeler

`/club-memory` sayfasında kulüp numarasını girin, PDF veya DOCX seçip başlık/kategoriyle yükleyin. En fazla 10 MiB kabul edilir. PDF `%PDF-` imza başlangıcıyla; DOCX ZIP paketindeki `[Content_Types].xml` ve `word/document.xml` ile doğrulanır. Uzantı tek başına yeterli sayılmaz. Depolama adı UUID'dir ve public URL verilmez. İndirme API üzerinden yapılır ve oturum/üyelik doğrulanır.

Belge metadata'sı `PATCH /api/memory/documents/<id>` ile değiştirilebilir; `{"archive":true}` yumuşak arşivlemedir. Dosya fiziksel olarak otomatik silinmez. Depolama volume'ü yedekleme politikasına DB yedeğinden ayrı dahil edilmelidir.

## Kararlar

Arayüzde başlık, ayrıntı ve karar tarihiyle karar kaydedin. Liste karar geçmişini ve ayrıntısını gösterir. API: `POST /api/memory/decisions`, `PATCH /api/memory/decisions/<id>`. İsteğe bağlı belge bağı SQL'de aynı kulüp kapsamında kontrol edilir; toplantı referansı serbest metindir, mevcut toplantı modeli olmadığı için FK değildir.

## Görevler

Görev oluştururken başlık, opsiyonel aktif kulüp üyesi kullanıcı ID'si, son tarih ve öncelik girin. Geçişler: `Open -> InProgress -> Completed`; `Open` veya `InProgress` durumundan `Cancelled` mümkündür. Tamamlanmış/iptal edilmiş görevler tekrar açılmaz. SQL ve backend geçişi denetler. Görev detayında açıklama, sorumlu ID, tarih ve durum yer alır.

## Devir teslim

1. Mevcut aktif temsilci, aynı kulübün aktif üyesi ve `Club Representative` rolüne sahip farklı bir kullanıcıyı devralan aday olarak seçerek taslak açar. Tek aktif temsilci filtresi nedeniyle devralan bu sırada `Member` üyeliğinde kalır.
2. Başlatın; aynı kulübün mevcut belgelerini, kararlarını ve açık görevlerini devre ilişkilendirin.
3. Devreden kullanıcı giriş yapıp “Benim onayım” eylemini yürütür.
4. Devralan kullanıcı kendi hesabıyla giriş yapıp onayını verir.
5. Her iki zaman damgası olmadan `Completed` kabul edilmez. Devreden kendi oturumuyla devir tarihini göndererek tamamlar. SQL transaction'ı devredeni `Member`, devralanı `Representative` yapar ve durumu atomik tamamlar.
6. Devir ayrıntıları ilişkili belge/karar/görev listesini gösterir.

Şu anki veri modelinde eski yönetim dönemi ayrı saklanmadığından devreden kullanıcı devir oluşturma anında aktif kulüp temsilcisi olmalıdır. Gerçek kullanıcı adına onay üretmeyin.

## Testler

```powershell
.\.venv\Scripts\python.exe -m unittest tests.test_corporate_memory -v
.\.venv\Scripts\python.exe -m unittest tests.test_collaborations -v
.\.venv\Scripts\python.exe -m unittest tests.test_participants tests.test_finance -v
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

A06/A07/A09 canlı testleri kendi opt-in koşullarını ve benzersiz fixture'larını gerektirir. A06 için `SOCIETAS_RUN_SQLSERVER_TESTS=1` ve fixture kurulum betikleri gerekir; `SOCIETAS_TEST_FIXTURE_CONNECTION` fixture ID sorgusunu runtime app bağlantısından ayırır. A07 SQL-only test harness fixture DML yaptığı için yalnızca ayrı, izole SQL test sürecinde yetkili bağlantı kullanın; Compose web runtime kimliğini değiştirmeyin. A09 için `SOCIETAS_RUN_A09_SQLSERVER_TESTS=1`, `SOCIETAS_TEST_FIXTURE_CONNECTION`, gerçek düşük yetkili `SOCIETAS_DB_CONNECTION` ve çalışan web konteyneri gerekir. A09 testi kendi benzersiz fixture'larını kurar, HTTP API'yi iki ayrı cookie oturumuyla çağırır ve sadece kendi etiketini temizler. Gerçek parolaları komut satırına/loglara yazdırmayın. Çalıştırılmayan testler PASS değildir.

## API özeti

- `GET /api/memory/{documents|decisions|tasks|handovers}?clubId=<id>`
- `POST /api/memory/documents` (multipart: clubId, title, description, category, file)
- `GET /api/memory/documents/<id>/download`
- `PATCH /api/memory/documents/<id>`
- `POST/PATCH /api/memory/decisions[/<id>]`
- `POST /api/memory/tasks`; `PATCH /api/memory/tasks/<id>`
- `POST /api/memory/handovers`; `GET /api/memory/handovers/<id>`
- `POST /api/memory/handovers/<id>/links` (`Document`, `Decision`, `Task`)
- `POST /api/memory/handovers/<id>/actions` (`start`, `confirm`, `complete`, `cancel`)

## Kapanış doğrulaması

29.11.2026'da A09 live HTTP/SQL kabul testi ve A05–A08 regresyonları çalıştırıldı. İki ayrı kimliği doğrulanmış oturumla devir tamamlandı; kulüpler arası ve anonim dosya erişimi reddedildi; private volume indirmesi byte-eşleşmeli doğrulandı. Fixture ve dosya temizliği, veri sayımları ve A09 metadata/izin kontrolleri geçti. Ayrıntılı komutlar ve sonuçlar `docs/reports/ASAMA_09_RAPORU.md` içindedir. Görsel tarayıcı GUI testi bu kapanışta çalıştırılmadı; kullanılan A09 kabul testi gerçek HTTP istemcisiyle Flask konteynerine bağlandı.

29.11.2026 tarihli devam doğrulamasında standart keşif (55 PASS, 13 opt-in SKIP, 0 FAIL) ve A05/A06 API-birim, A08 ve A09 birim regresyonları (47/47) geçti. Docker Engine pipe'ı, LocalDB ve `127.0.0.1:5057` erişilemediğinden canlı SQL/API, dosya indirme, devir ve tarayıcı akışları bu oturumda yeniden çalıştırılamadı. Önceki canlı sonuçlar geçmiş kanıt olarak korunmuştur; bu nedenle güncel kabul kararı raporda KISMEN TAMAMLANDI'dır. Canlı testleri çalıştırmadan bu aşamayı yeniden kapatmayın.
