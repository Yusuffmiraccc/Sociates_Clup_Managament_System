(() => {
  const list = document.getElementById("my-club-list");
  const message = document.getElementById("my-club-message");
  if (!list || !message) return;
  const userId = String(list.dataset.userId || "");

  async function getJson(path) {
    const response = await fetch(path, { headers: { Accept: "application/json" } });
    const payload = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(payload.error || `HTTP ${response.status}`);
    return payload;
  }

  function text(tag, value) {
    const node = document.createElement(tag);
    node.textContent = value == null || value === "" ? "—" : String(value);
    return node;
  }

  function detail(label, value) {
    const row = document.createElement("p");
    const name = document.createElement("strong");
    name.textContent = `${label}: `;
    row.append(name, document.createTextNode(value || "Belirtilmemiş"));
    return row;
  }

  function section(card, title, rows, emptyText, error) {
    const area = document.createElement("section");
    area.append(text("h3", title));
    if (error) {
      area.append(text("p", `${title} yüklenemedi: ${error.message || "İstek başarısız."}`));
    } else if (!rows.length) {
      area.append(text("p", emptyText));
    } else {
      const ul = document.createElement("ul");
      for (const row of rows) ul.append(text("li", row));
      area.append(ul);
    }
    card.append(area);
  }

  function settledValue(result, key) {
    if (result.status === "rejected") return { value: [], error: result.reason };
    return { value: Array.isArray(result.value[key]) ? result.value[key] : [], error: null };
  }

  function dateRange(event) {
    const start = event.StartDateTime ? new Date(event.StartDateTime).toLocaleString("tr-TR") : "";
    const end = event.EndDateTime ? new Date(event.EndDateTime).toLocaleString("tr-TR") : "";
    return [start, end].filter(Boolean).join(" – ");
  }

  async function participantRows(events) {
    const results = await Promise.all(events.map(async (event) => {
      try {
        const data = await getJson(`/api/events/${encodeURIComponent(event.EventID)}/participants`);
        return { event, people: data.participants || [] };
      } catch (error) {
        return { event, error };
      }
    }));
    return results;
  }

  async function render() {
    message.textContent = "Kulüp bilgileriniz yükleniyor…";
    list.replaceChildren();
    try {
      const { clubs = [] } = await getJson("/api/clubs");
      const memberships = await Promise.all(clubs.map(async (club) => {
        const { members = [] } = await getJson(`/api/clubs/${encodeURIComponent(club.ClubID)}/members`);
        const membership = members.find((member) =>
          String(member.UserID) === userId && member.IsActive && member.MembershipType === "Representative",
        );
        return membership ? { club, membership } : null;
      }));
      const mine = memberships.filter(Boolean);
      if (!mine.length) {
        message.textContent = "Etkin kulüp temsilciliği üyeliğiniz bulunmuyor.";
        return;
      }

      const results = await Promise.allSettled([
        getJson("/api/events"),
        getJson("/api/resources/allocations"),
        getJson("/api/resources/equipment-allocations"),
        getJson("/api/finance/budgets"),
        getJson("/api/finance/expenses"),
      ]);
      const events = settledValue(results[0], "events");
      const halls = settledValue(results[1], "allocations");
      const equipment = settledValue(results[2], "allocations");
      const budgets = settledValue(results[3], "budgets");
      const expenses = settledValue(results[4], "expenses");

      for (const { club, membership } of mine) {
        const clubId = String(club.ClubID);
        const card = document.createElement("article");
        card.className = "card";
        card.append(text("h2", club.ClubName || "Kulüp"));
        card.append(
          detail("Durum", club.IsActive ? "Aktif" : "Pasif"),
          detail("Danışman", club.AdvisorName),
          detail("Kuruluş tarihi", club.FoundedDate),
          detail("Açıklama", club.Description),
          detail("Üyelik başlangıcı", membership.JoinedAt),
        );

        const clubEvents = events.value.filter((event) => String(event.ClubID) === clubId);
        section(card, "Etkinlikler", clubEvents.map((event) =>
          `${event.Title} · ${event.Status} · ${dateRange(event)}`,
        ), "Etkinlik kaydı bulunamadı.", events.error);

        const participantResults = events.error ? [] : await participantRows(clubEvents);
        const participantError = participantResults.find((result) => result.error)?.error;
        const participantSummary = participantResults
          .filter((result) => result.event && !result.error)
          .flatMap(({ event, people }) => people.map((person) =>
            `${event.Title} · ${person.FullName} · ${person.Status}`,
          ));
        section(card, "Katılımcı kayıtları", participantSummary,
          clubEvents.length ? "Katılımcı kaydı bulunamadı." : "Önce bir etkinlik kaydı gerekir.", participantError);

        section(card, "Salon tahsisleri", halls.value
          .filter((allocation) => String(allocation.ClubID) === clubId)
          .map((allocation) => `${allocation.Title} · ${allocation.HallName} · ${allocation.AllocationStatus} · ${dateRange(allocation)}`),
        "Salon tahsisi bulunamadı.", halls.error);

        section(card, "Ekipman tahsisleri", equipment.value
          .filter((allocation) => String(allocation.ClubID) === clubId)
          .map((allocation) => `${allocation.Title} · ${allocation.EquipmentName} · ${allocation.Quantity} adet · ${allocation.AllocationStatus}`),
        "Ekipman tahsisi bulunamadı.", equipment.error);

        section(card, "Bütçe bakiyeleri", budgets.value
          .filter((budget) => String(budget.ClubID) === clubId)
          .map((budget) => `${budget.AcademicYear} · tahsis ${budget.BudgetAmount} TL · kullanılabilir ${budget.AvailableBudget} TL`),
        "Bütçe kaydı bulunamadı.", budgets.error);

        section(card, "Gider talepleri", expenses.value
          .filter((expense) => String(expense.ClubID) === clubId)
          .map((expense) => `${expense.EventTitle} · ${expense.ExpenseType} · ${expense.Amount} TL · ${expense.Status} · ödenen ${expense.PaidTotal} TL`),
        "Gider talebi bulunamadı.", expenses.error);
        list.append(card);
      }
      message.textContent = `${mine.length} kulübünüzün özeti yüklendi.`;
    } catch (error) {
      message.textContent = error.message || "Kulüp bilgileri yüklenemedi.";
    }
  }

  render();
})();
