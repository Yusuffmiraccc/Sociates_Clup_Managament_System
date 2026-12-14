(() => {
  const params = new URLSearchParams(location.search);
  const message = document.querySelector("#participant-message");
  const list = document.querySelector("#participant-list");
  const form = document.querySelector("#register-form");
  const select = document.querySelector("#event-select");
  const csrf = document.querySelector('meta[name="csrf-token"]').content;

  async function getJson(url, options = {}) {
    const response = await fetch(url, { ...options, headers: { Accept: "application/json", ...(options.headers || {}) } });
    const data = await response.json();
    if (!response.ok) throw new Error(data.error || "İstek tamamlanamadı.");
    return data;
  }

  async function loadParticipants() {
    const eventId = select.value;
    form.hidden = !eventId;
    list.replaceChildren();
    if (!eventId) { message.textContent = "Katılımcıları görmek için bir etkinlik seçin."; return; }
    message.textContent = "Katılımcılar yükleniyor…";
    try {
      const data = await getJson(`/api/events/${encodeURIComponent(eventId)}/participants?participants`);
      list.replaceChildren(...data.participants.map((person) => {
        const li = document.createElement("li");
        li.textContent = `${person.FullName} — ${person.Status}`;
        return li;
      }));
      message.textContent = data.participants.length ? "" : "Henüz katılımcı yok.";
    } catch (error) { message.textContent = error.message; }
  }

  async function loadEvents() {
    try {
      const data = await getJson("/api/events");
      select.replaceChildren(new Option("Etkinlik seçin", ""), ...data.events.map((event) =>
        new Option(`#${event.EventID} · ${event.Title} · ${event.Status}`, event.EventID),
      ));
      const requested = params.get("eventId");
      if (requested && data.events.some((event) => String(event.EventID) === requested)) select.value = requested;
      message.textContent = data.events.length ? "Bir etkinlik seçin." : "Görüntülenebilir etkinlik bulunamadı.";
      await loadParticipants();
    } catch (error) { select.replaceChildren(new Option("Etkinlikler alınamadı", "")); message.textContent = error.message; }
  }

  select.addEventListener("change", () => {
    const next = new URL(location.href);
    if (select.value) next.searchParams.set("eventId", select.value); else next.searchParams.delete("eventId");
    history.replaceState(null, "", next);
    loadParticipants();
  });

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const button = form.querySelector("button");
    button.disabled = true;
    message.textContent = "Kayıt yapılıyor…";
    try {
      await getJson(`/api/events/${encodeURIComponent(select.value)}/participants`, {
        method: "POST", headers: { "X-CSRF-Token": csrf },
      });
      message.textContent = "Etkinliğe kaydınız oluşturuldu.";
      await loadParticipants();
    } catch (error) { message.textContent = error.message; }
    finally { button.disabled = false; }
  });

  loadEvents();
})();
