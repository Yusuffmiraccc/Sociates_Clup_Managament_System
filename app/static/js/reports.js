(() => {
  const form = document.querySelector("#report-form");
  const filters = document.querySelector("#report-filters");
  const message = document.querySelector("#report-message");
  const table = document.querySelector("#report-table");
  const fields = {
    "club-events": [["from", "Başlangıç", "datetime-local"], ["to", "Bitiş", "datetime-local"], ["clubId", "Kulüp numarası", "number"], ["eventTypeId", "Etkinlik türü numarası", "number"], ["eventStatus", "Etkinlik durumu", "status"]],
    "hall-usage": [["from", "Başlangıç", "datetime-local"], ["to", "Bitiş", "datetime-local"], ["hallId", "Salon numarası", "number"], ["eventStatus", "Etkinlik durumu", "status"], ["allocationStatus", "Tahsis durumu", "allocation"]],
    "budget-expenses": [["clubId", "Kulüp numarası", "number"], ["academicYear", "Akademik yıl", "year"]],
    "equipment-usage": [["from", "Başlangıç", "datetime-local"], ["to", "Bitiş", "datetime-local"], ["equipmentId", "Ekipman numarası", "number"], ["allocationStatus", "Tahsis durumu", "allocation"], ["includeUnused", "Kullanılmayanları ekle", "boolean"]],
  };

  function renderFilters() {
    filters.replaceChildren();
    for (const [name, title, kind] of fields[form.elements.report.value]) {
      const label = document.createElement("label"); label.textContent = title;
      let control;
      if (kind === "status" || kind === "allocation" || kind === "boolean") {
        control = document.createElement("select");
        const options = kind === "status" ? [["", "Tümü"], ["Draft", "Taslak"], ["Submitted", "Gönderildi"], ["Approved", "Onaylandı"], ["Rejected", "Reddedildi"], ["Cancelled", "İptal edildi"]]
          : kind === "allocation" ? [["", "Tümü"], ["Active", "Aktif"], ["Cancelled", "İptal edildi"]]
            : [["", "Varsayılan (evet)"], ["true", "Evet"], ["false", "Hayır"]];
        for (const [value, text] of options) control.add(new Option(text, value));
      } else {
        control = document.createElement("input"); control.type = kind;
        if (kind === "number") { control.min = "1"; control.step = "1"; }
        if (kind === "year") { control.placeholder = "2026-2027"; control.pattern = "[0-9]{4}-[0-9]{4}"; }
      }
      control.name = name; label.append(control); filters.append(label);
    }
  }

  form.elements.report.addEventListener("change", renderFilters);
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const report = form.elements.report.value;
    const params = new URLSearchParams();
    for (const control of filters.querySelectorAll("input, select")) {
      if (!control.value) continue;
      const value = control.type === "datetime-local" && control.value.length === 16 ? `${control.value}:00` : control.value;
      params.set(control.name, value);
    }
    message.textContent = "Rapor yükleniyor…";
    table.tHead.replaceChildren(); table.tBodies[0].replaceChildren();
    try {
      const response = await fetch(`/api/reports/${encodeURIComponent(report)}?${params}`, { headers: { Accept: "application/json" } });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Rapor alınamadı.");
      const rows = data.rows || [];
      if (!rows.length) { message.textContent = "Bu ölçütler için rapor kaydı bulunamadı."; return; }
      const columns = Object.keys(rows[0]);
      const header = document.createElement("tr");
      for (const column of columns) { const cell = document.createElement("th"); cell.scope = "col"; cell.textContent = column; header.append(cell); }
      table.tHead.append(header);
      for (const row of rows) {
        const tr = document.createElement("tr");
        for (const column of columns) { const td = document.createElement("td"); td.textContent = row[column] == null ? "—" : String(row[column]); tr.append(td); }
        table.tBodies[0].append(tr);
      }
      message.textContent = `${rows.length} kayıt gösteriliyor.`;
    } catch (error) { message.textContent = error.message; }
  });
  renderFilters();
})();
