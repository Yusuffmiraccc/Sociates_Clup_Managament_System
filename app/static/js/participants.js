
(() => {
  "use strict";

  const params = new URLSearchParams(location.search);
  const message = document.querySelector("#participant-message");
  const list = document.querySelector("#participant-list");
  const form = document.querySelector("#register-form");
  const select = document.querySelector("#event-select");
  const csrfMeta = document.querySelector('meta[name="csrf-token"]');
  const registerButton = form?.querySelector('button[type="submit"]');

  if (
    !message ||
    !list ||
    !form ||
    !select ||
    !csrfMeta ||
    !registerButton
  ) {
    console.error("Katılımcı sayfasında gerekli HTML elemanları bulunamadı.");
    return;
  }

  const csrf = csrfMeta.content;

  async function getJson(url, options = {}) {
    const headers = {
      Accept: "application/json",
      ...(options.headers || {}),
    };

    if (options.body) {
      headers["Content-Type"] = "application/json";
    }

    const response = await fetch(url, {
      ...options,
      headers,
      credentials: "same-origin",
    });

    let data;

    try {
      data = await response.json();
    } catch {
      throw new Error("Sunucudan geçerli bir yanıt alınamadı.");
    }

    if (!response.ok) {
      throw new Error(data.error || "İstek tamamlanamadı.");
    }

    return data;
  }

  async function loadParticipants() {
    const eventId = select.value;

    form.hidden = !eventId;
    list.replaceChildren();

    if (!eventId) {
      message.textContent = "Katılımcıları görmek için bir etkinlik seçin.";
      return;
    }

    message.textContent = "Katılımcılar yükleniyor…";

    try {
      const data = await getJson(
        `/api/events/${encodeURIComponent(eventId)}/participants`
      );

      const participants = Array.isArray(data.participants)
        ? data.participants
        : [];

      list.replaceChildren(
        ...participants.map((person) => {
          const li = document.createElement("li");
          li.textContent = `${person.FullName} — ${person.Status}`;
          return li;
        })
      );

      message.textContent = participants.length
        ? ""
        : "Henüz katılımcı yok.";
    } catch (error) {
      message.textContent = error.message;
    }
  }

  async function loadEvents() {
    select.disabled = true;
    message.textContent = "Etkinlikler yükleniyor…";

    try {
      const data = await getJson("/api/events");
      const events = Array.isArray(data.events) ? data.events : [];

      select.replaceChildren(
        new Option("Etkinlik seçin", ""),
        ...events.map(
          (event) =>
            new Option(
              `#${event.EventID} · ${event.Title} · ${event.Status}`,
              String(event.EventID)
            )
        )
      );

      const requestedEventId = params.get("eventId");

      if (
        requestedEventId &&
        events.some(
          (event) => String(event.EventID) === requestedEventId
        )
      ) {
        select.value = requestedEventId;
      }

      message.textContent = events.length
        ? "Bir etkinlik seçin."
        : "Görüntülenebilir etkinlik bulunamadı.";

      await loadParticipants();
    } catch (error) {
      select.replaceChildren(new Option("Etkinlikler alınamadı", ""));
      form.hidden = true;
      list.replaceChildren();
      message.textContent = error.message;
    } finally {
      select.disabled = false;
    }
  }

  select.addEventListener("change", () => {
    const nextUrl = new URL(location.href);

    if (select.value) {
      nextUrl.searchParams.set("eventId", select.value);
    } else {
      nextUrl.searchParams.delete("eventId");
    }

    history.replaceState(null, "", nextUrl);
    loadParticipants();
  });

  form.addEventListener("submit", async (event) => {
    event.preventDefault();

    const eventId = select.value;

    if (!eventId) {
      message.textContent = "Önce bir etkinlik seçin.";
      return;
    }

    registerButton.disabled = true;
    select.disabled = true;
    message.textContent = "Katılımcı kaydediliyor…";

    try {
      const data = await getJson(
        `/api/events/${encodeURIComponent(eventId)}/participants`,
        {
          method: "POST",
          headers: {
            "X-CSRF-Token": csrf,
          },
        }
      );

      message.textContent =
        data.participant?.FullName
          ? `${data.participant.FullName} etkinliğe kaydedildi.`
          : "Katılımcı başarıyla kaydedildi.";

      form.reset();
      await loadParticipants();
    } catch (error) {
      message.textContent = error.message;
    } finally {
      registerButton.disabled = false;
      select.disabled = false;
    }
  });

  loadEvents();
})();
