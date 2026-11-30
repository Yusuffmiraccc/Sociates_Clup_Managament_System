(() => {
  const params = new URLSearchParams(location.search);
  const eventId = params.get("eventId");
  const message = document.querySelector("#message");
  const list = document.querySelector("#participant-list");
  const form = document.querySelector("#register-form");
  if (!eventId || !/^\d+$/.test(eventId) || Number(eventId) < 1) {
    message.textContent = "Geçerli bir eventId gerekli.";
    form.hidden = true;
    return;
  }
  const endpoint = `/api/events/${encodeURIComponent(eventId)}/participants`;
  async function load() {
    message.textContent = "Katılımcılar yükleniyor…";
    try {
      const response = await fetch(endpoint + "?participants", { headers: { Accept: "application/json" } });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Liste alınamadı.");
      list.replaceChildren(...data.participants.map((person) => {
        const li = document.createElement("li");
        li.textContent = `${person.FullName} — ${person.Status}`;
        return li;
      }));
      message.textContent = data.participants.length ? "" : "Henüz katılımcı yok.";
    } catch (error) { message.textContent = error.message; }
  }
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const button = form.querySelector("button");
    button.disabled = true;
    message.textContent = "Kayıt yapılıyor…";
    try {
      const response = await fetch(endpoint, { method: "POST", headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content } });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Kayıt başarısız.");
      message.textContent = "Etkinliğe kaydınız oluşturuldu.";
      await load();
    } catch (error) { message.textContent = error.message; }
    finally { button.disabled = false; }
  });
  load();
})();
