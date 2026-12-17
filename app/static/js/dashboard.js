(() => {
  const body = document.body;
  const message = document.getElementById("dashboard-message");
  const canEvents = body.dataset.canEvents === "1";
  const canBudget = body.dataset.canBudget === "1";
  const isCoordinator = body.dataset.canHalls === "1";
  // Match the application's existing dashboard precedence: Coordinator,
  // then Club Representative, then Financial Officer.
  const view = isCoordinator ? "coordinator" : canEvents ? "representative" : canBudget ? "finance" : "unauthorized";
  const formatMoney = (value) => new Intl.NumberFormat("tr-TR", {
    style: "currency", currency: "TRY", maximumFractionDigits: 0,
  }).format(Number(value) || 0);
  const formatDate = (value) => {
    const parsed = new Date(value);
    return Number.isNaN(parsed.getTime()) ? "—" : new Intl.DateTimeFormat("tr-TR", {
      day: "2-digit", month: "short", year: "numeric",
    }).format(parsed);
  };
  const escape = (value) => String(value ?? "—").replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[character]);
  const panelFor = (id) => document.getElementById(id)?.closest(".dash-stat, .dash-panel");
  const showPanel = (id, visible) => {
    const panel = panelFor(id);
    if (panel) panel.hidden = !visible;
  };
  const setRows = (id, rows, columns, emptyText) => {
    const target = document.getElementById(id);
    if (!target) return;
    const span = id === "upcoming-events" ? 5 : 4;
    target.innerHTML = rows.length
      ? rows.map((row) => `<tr>${columns(row).map((cell) => `<td>${cell}</td>`).join("")}</tr>`).join("")
      : `<tr><td colspan="${span}">${escape(emptyText)}</td></tr>`;
  };
  const unavailableMessage = (error) => error.status === 401
    ? "Oturumunuz sona ermiş. Yeniden giriş yapın."
    : error.status === 403
      ? "Bu özet için görüntüleme yetkiniz yok."
      : "Veri şu anda alınamıyor. Lütfen daha sonra yeniden deneyin.";
  async function get(url) {
    const response = await fetch(url, { headers: { Accept: "application/json" } });
    let data;
    try { data = await response.json(); } catch { data = {}; }
    if (!response.ok) {
      const error = new Error(data.error || "Veri alınamadı.");
      error.status = response.status;
      throw error;
    }
    return data;
  }
  const eventName = (event) => event.Title || event.EventTitle || "Etkinlik";
  const eventClub = (event) => event.ClubName || event.Club || "—";
  const eventDate = (event) => event.StartDateTime || event.EventDate || null;
  const statusLabel = (value) => ({
    Draft: "Taslak", Submitted: "Beklemede", Approved: "Onaylandı",
    Rejected: "Reddedildi", Cancelled: "İptal edildi", Active: "Aktif tahsis",
  })[value] || value || "—";
  const statusClass = (value) => value === "Approved" ? "approved" : value === "Rejected" ? "rejected" : "pending";
  let failedSummaries = 0;
  const jobs = [];
  const load = (promise, onFailure) => jobs.push(promise.catch((error) => {
    failedSummaries += 1;
    onFailure(error);
  }));

  // Hide the whole card/panel before requests begin so inaccessible panels
  // never flash or trigger API traffic for the selected dashboard role.
  showPanel("club-count", view === "coordinator");
  showPanel("event-count", view === "coordinator" || view === "representative");
  showPanel("pending-count", view === "finance");
  showPanel("budget-remaining", view === "representative");
  showPanel("budget-summary", view === "finance");
  showPanel("upcoming-events", view === "coordinator" || view === "representative");
  showPanel("recent-applications", view === "coordinator" || view === "representative");
  showPanel("hall-summary", view === "coordinator");
  const createEventLink = document.querySelector(".dashboard-welcome .button-link");
  if (createEventLink) createEventLink.hidden = view !== "representative";

  if (view === "unauthorized") {
    message.textContent = "Bu dashboard özeti için geçerli bir rol bulunamadı.";
    return;
  }

  if (view === "coordinator" || view === "representative") {
    const endpoint = view === "representative" ? "/api/dashboard/events" : "/api/events";
    load(get(endpoint).then(({ events = [] }) => {
      document.getElementById("event-count").textContent = events.length;
      const upcoming = events
        .filter((event) => eventDate(event) && new Date(eventDate(event)) >= new Date() && event.Status !== "Cancelled")
        .sort((a, b) => new Date(eventDate(a)) - new Date(eventDate(b)));
      setRows("upcoming-events", upcoming.slice(0, 5), (event) => {
        const when = eventDate(event);
        const stamp = when ? new Date(when) : null;
        return [
          escape(formatDate(when)), escape(eventName(event)), escape(eventClub(event)),
          stamp ? escape(new Intl.DateTimeFormat("tr-TR", { hour: "2-digit", minute: "2-digit" }).format(stamp)) : "—",
          `<span class="status-pill ${statusClass(event.Status)}">${escape(statusLabel(event.Status))}</span>`,
        ];
      }, "Yaklaşan etkinlik bulunamadı.");
      const applications = events
        .filter((event) => ["Submitted", "Approved", "Rejected"].includes(event.Status))
        .sort((a, b) => new Date(eventDate(b) || 0) - new Date(eventDate(a) || 0));
      setRows("recent-applications", applications.slice(0, 5), (event) => [
        escape(eventClub(event)), escape(eventName(event)),
        `<span class="status-pill ${statusClass(event.Status)}">${escape(statusLabel(event.Status))}</span>`,
        escape(formatDate(eventDate(event))),
      ], "Başvuru kaydı bulunamadı.");
    }), (error) => {
      const text = unavailableMessage(error);
      document.getElementById("event-count").textContent = "—";
      setRows("upcoming-events", [], () => [], text);
      setRows("recent-applications", [], () => [], text);
    });
  }

  if (view === "coordinator") {
    load(get("/api/clubs").then(({ clubs = [] }) => {
      document.getElementById("club-count").textContent = clubs.filter((club) => club.IsActive !== false).length;
    }), () => { document.getElementById("club-count").textContent = "—"; });
    load(Promise.all([get("/api/resources/halls"), get("/api/reports/hall-usage?allocationStatus=Active")]).then(([hallData, usageData]) => {
      const halls = hallData.halls || [];
      const activeAllocations = usageData.rows || [];
      const bodyRows = halls.flatMap((hall) => {
        const matching = activeAllocations.filter((allocation) => allocation.HallID === hall.HallID && allocation.AllocationStatus === "Active");
        const records = matching.length ? matching : [null];
        return records.map((allocation) => {
          const event = allocation
            ? `${allocation.EventTitle || "Etkinlik"}${allocation.ClubName ? ` · ${allocation.ClubName}` : ""}`
            : "Aktif tahsis yok";
          const usage = allocation
            ? `${hall.IsActive === false ? "Pasif salon · " : ""}${statusLabel(allocation.AllocationStatus)} · ${statusLabel(allocation.EventStatus)}`
            : hall.IsActive === false ? "Pasif" : "Uygun · aktif tahsis yok";
          return `<tr><td>${escape(hall.HallName)}</td><td>${escape(event)}</td><td>${escape(hall.Capacity ?? allocation?.Capacity ?? "—")}</td><td>${escape(usage)}</td></tr>`;
        });
      });
      const target = document.getElementById("hall-summary");
      target.innerHTML = bodyRows.length
        ? `<div class="table-wrap"><table class="dash-table"><thead><tr><th>Salon</th><th>Tahsis / kullanım</th><th>Kapasite</th><th>Durum</th></tr></thead><tbody>${bodyRows.join("")}</tbody></table></div>`
        : "Salon kaydı bulunamadı.";
    }), (error) => { document.getElementById("hall-summary").textContent = unavailableMessage(error); });
  }

  if (view === "representative" || view === "finance") {
    load(get("/api/finance/budgets").then(({ budgets = [] }) => {
      const total = budgets.reduce((sum, row) => sum + Number(row.BudgetAmount || 0), 0);
      const remaining = budgets.reduce((sum, row) => sum + Number(row.AvailableBudget || 0), 0);
      const spent = Math.max(0, total - remaining);
      const remainingCard = document.getElementById("budget-remaining");
      if (remainingCard) {
        remainingCard.textContent = formatMoney(remaining);
        document.getElementById("budget-note").textContent = `${formatMoney(total)} toplam tahsis · ${budgets.length} bütçe`;
      }
      if (view === "finance") {
        const percent = total > 0 ? Math.max(0, Math.min(100, (spent / total) * 100)) : 0;
        document.getElementById("budget-summary").innerHTML = total > 0
          ? `<div class="donut-chart" style="--spent:${percent}%" role="img" aria-label="Bütçenin yüzde ${Math.round(percent)} kadarı onaylanmış giderlere ayrılmış"><div><strong>%${Math.round(percent)}</strong><span>Onaylandı</span></div></div><div class="budget-legend"><div><i class="legend-dot dot-blue"></i><span>Onaylanan gider</span><strong>${formatMoney(spent)}</strong></div><div><i class="legend-dot dot-mint"></i><span>Kullanılabilir</span><strong>${formatMoney(remaining)}</strong></div><div><i class="legend-dot dot-lilac"></i><span>Toplam tahsis</span><strong>${formatMoney(total)}</strong></div></div>`
          : "Bu kapsamda bütçe kaydı bulunamadı.";
      }
    }), (error) => {
      if (view === "representative") {
        document.getElementById("budget-remaining").textContent = "—";
        document.getElementById("budget-note").textContent = unavailableMessage(error);
      } else {
        document.getElementById("budget-summary").textContent = unavailableMessage(error);
      }
    });
  }

  if (view === "finance") {
    document.getElementById("pending-count").textContent = "—";
    const hint = panelFor("pending-count")?.querySelector("small");
    if (hint) hint.textContent = "Başvuru sayısı için bu role açık bir servis yok.";
  }

  Promise.all(jobs).then(() => {
    message.textContent = failedSummaries
      ? "Bazı özetler yüklenemedi. İlgili modüle gidip tekrar deneyebilirsiniz."
      : view === "finance"
        ? "Bütçe özeti yüklendi. Bekleyen etkinlik başvurusu sayısı mevcut API tarafından sağlanmıyor."
        : "Özetler mevcut uygulama servislerinden yüklendi.";
  });
})();
