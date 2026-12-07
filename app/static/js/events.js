(() => {
  const token = document.querySelector('meta[name="csrf-token"]').content;
  const message = document.querySelector("#message");
  const api = async (url, method = "GET", body) => {
    const headers = { Accept: "application/json" }, options = { method, headers };
    if (body !== undefined) { headers["Content-Type"] = "application/json"; headers["X-CSRF-Token"] = token; options.body = JSON.stringify(body); }
    const response = await fetch(url, options), data = await response.json();
    if (!response.ok) throw new Error(data.error || "İstek başarısız."); return data;
  };
  const date = (value) => value ? new Date(value).toLocaleString("tr-TR") : "";
  async function load() {
    try {
      const data = await api("/api/events");
      document.querySelector("#events").replaceChildren(...data.events.map((event) => {
        const item = document.createElement("li");
        const title = document.createElement("strong"); title.textContent = `${event.Title} — ${event.Status}`;
        const info = document.createTextNode(` · ${event.ClubName} · ${date(event.StartDateTime)}–${date(event.EndDateTime)} · ${event.ExpectedParticipants} kişi`);
        item.append(title, info);
        const act = (label, action) => { const b = document.createElement("button"); b.type = "button"; b.textContent = label; b.addEventListener("click", async () => { try { await action(); message.textContent = "İşlem tamamlandı."; await load(); } catch (e) { message.textContent = e.message; } }); item.append(b); };
        if (event.Status === "Draft") act("Başvur", () => api(`/api/events/${event.EventID}/submit`, "POST", {}));
        if (event.Status === "Submitted") {
          act("Onayla", () => api(`/api/events/${event.EventID}/review`, "POST", { decision: "Approved" }));
          act("Reddet", () => { const note = prompt("Ret nedeni"); return note ? api(`/api/events/${event.EventID}/review`, "POST", { decision: "Rejected", note }) : Promise.reject(new Error("Ret nedeni gerekli.")); });
        }
        if (["Draft", "Submitted", "Approved"].includes(event.Status)) act("İptal", () => api(`/api/events/${event.EventID}/cancel`, "POST", {}));
        return item;
      }));
    } catch (error) { message.textContent = error.message; }
  }
  document.querySelector("#event-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const d = Object.fromEntries(new FormData(event.currentTarget));
    try {
      await api("/api/events", "POST", { ...d, clubId: Number(d.clubId), eventTypeId: Number(d.eventTypeId), expectedParticipants: Number(d.expectedParticipants), startDateTime: d.startDateTime + (d.startDateTime.length === 16 ? ":00" : ""), endDateTime: d.endDateTime + (d.endDateTime.length === 16 ? ":00" : "") });
      event.currentTarget.reset(); message.textContent = "Taslak oluşturuldu."; await load();
    } catch (e) { message.textContent = e.message; }
  });
  load();
})();
