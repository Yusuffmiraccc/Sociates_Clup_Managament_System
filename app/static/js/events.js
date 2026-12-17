
(() => {
  "use strict";

  const tokenElement = document.querySelector('meta[name="csrf-token"]');
  const token = tokenElement ? tokenElement.content : "";
  const role = document.body.dataset.role;
  const message = document.querySelector("#message");

  const STATUS_LABELS = {
    Draft: "Taslak",
    Submitted: "Gönderildi",
    Approved: "Onaylandı",
    Rejected: "Reddedildi",
    Cancelled: "İptal edildi",
  };

  const STATUS_ALIASES = {
    Draft: "Draft",
    Taslak: "Draft",
    Submitted: "Submitted",
    Gönderildi: "Submitted",
    "Gönderildi / İncelemede": "Submitted",
    Approved: "Approved",
    Onaylandı: "Approved",
    Rejected: "Rejected",
    Reddedildi: "Rejected",
    Cancelled: "Cancelled",
    "İptal edildi": "Cancelled",
  };

  function getStatus(event) {
    const rawStatus = String(event.Status ?? "").trim();
    return STATUS_ALIASES[rawStatus] || rawStatus;
  }

  async function api(url, method = "GET", body) {
    const headers = { Accept: "application/json" };
    const options = { method, headers };

    if (body !== undefined) {
      headers["Content-Type"] = "application/json";
      headers["X-CSRF-Token"] = token;
      options.body = JSON.stringify(body);
    }

    const response = await fetch(url, options);
    const data = await response.json().catch(() => ({}));

    if (!response.ok) {
      throw new Error(data.error || "İstek başarısız.");
    }

    return data;
  }

  function formatDate(value) {
    if (!value) return "—";

    const parsed = new Date(value);

    return Number.isNaN(parsed.getTime())
      ? String(value)
      : parsed.toLocaleString("tr-TR");
  }

  function showMessage(text) {
    if (message) message.textContent = text;
  }

  async function performAction(button, label, action) {
    button.disabled = true;

    try {
      await action();
      showMessage(`${label}: işlem başarıyla tamamlandı.`);
      await loadEvents();
    } catch (error) {
      showMessage(error.message || "İşlem başarısız.");
    } finally {
      button.disabled = false;
    }
  }

  function addAction(item, label, action, className = "") {
    const button = document.createElement("button");

    button.type = "button";
    button.textContent = label;

    if (className) button.className = className;

    button.addEventListener("click", () => {
      performAction(button, label, action);
    });

    item.append(" ", button);
  }

  function renderEvent(event, target, mode) {
    const item = document.createElement("li");
    const status = getStatus(event);

    const title = document.createElement("strong");
    title.textContent =
      `${event.Title} — ${STATUS_LABELS[status] || status}`;

    const info = document.createElement("p");
    const eventType =
      event.EventTypeName || event.EventType || "Tür belirtilmemiş";

    info.textContent = [
      `Kulüp: ${event.ClubName || event.ClubID || "—"}`,
      `Tür: ${eventType}`,
      `${formatDate(event.StartDateTime)} – ${formatDate(event.EndDateTime)}`,
      `Beklenen katılımcı: ${event.ExpectedParticipants ?? "—"}`,
    ].join(" · ");

    item.append(title, info);

    if (event.Description) {
      const description = document.createElement("p");
      description.textContent = event.Description;
      item.append(description);
    }

    if (status === "Rejected" && event.ReviewNote) {
      const note = document.createElement("p");
      note.textContent = `Ret gerekçesi: ${event.ReviewNote}`;
      item.append(note);
    }

    if (mode === "coordinator-pending" && status === "Submitted") {
      addAction(item, "Onayla", () =>
        api(`/api/events/${event.EventID}/review`, "POST", {
          decision: "Approved",
        })
      );

      addAction(item, "Reddet", async () => {
        const note = window.prompt("Ret gerekçesini yazın:");

        if (!note || !note.trim()) {
          throw new Error("Ret gerekçesi zorunludur.");
        }

        return api(`/api/events/${event.EventID}/review`, "POST", {
          decision: "Rejected",
          note: note.trim(),
        });
      });

      addAction(
        item,
        "İptal",
        async () => {
          if (!window.confirm("Bu başvuruyu iptal etmek istiyor musunuz?")) {
            throw new Error("İptal işleminden vazgeçildi.");
          }

          return api(`/api/events/${event.EventID}/cancel`, "POST", {});
        },
        "button-secondary"
      );
    }

    if (mode === "representative") {
      // Keep the submit action visible for every draft. Older versions of
      // usp_Event_List may not return CanSubmit, which previously hid the
      // button even when the event was eligible. The submit endpoint and
      // usp_Event_Submit remain authoritative for the seven-day rule.
      if (status === "Draft") {
        addAction(item, "Başvuruyu Gönder", () =>
          api(`/api/events/${event.EventID}/submit`, "POST", {})
        );
      }

      if (["Draft", "Submitted", "Approved"].includes(status)) {
        addAction(
          item,
          "İptal",
          async () => {
            if (!window.confirm("Bu etkinliği iptal etmek istiyor musunuz?")) {
              throw new Error("İptal işleminden vazgeçildi.");
            }

            return api(`/api/events/${event.EventID}/cancel`, "POST", {});
          },
          "button-secondary"
        );
      }

      if (status === "Cancelled") {
        addAction(
          item,
          "Sil",
          async () => {
            if (!window.confirm(
              "Bu iptal edilmiş etkinliği kalıcı olarak silmek istiyor musunuz? Bu işlem geri alınamaz."
            )) {
              throw new Error("Silme işleminden vazgeçildi.");
            }

            return api(`/api/events/${event.EventID}`, "DELETE", {});
          },
          "button-danger"
        );
      }
    }

    target.append(item);
  }

  function renderList(target, events, mode, emptyMessage) {
    if (!target) return;

    target.replaceChildren();

    if (!events.length) {
      const item = document.createElement("li");
      item.textContent = emptyMessage;
      target.append(item);
      return;
    }

    events.forEach((event) => renderEvent(event, target, mode));
  }

  function renderCoordinator(events) {
    const pending = events.filter(
      (event) => getStatus(event) === "Submitted"
    );

    renderList(
      document.querySelector("#application-list"),
      pending,
      "coordinator-pending",
      "İnceleme bekleyen başvuru bulunmuyor."
    );

    const filter = document.querySelector("#status-filter");
    const selectedStatus = filter ? filter.value : "All";

    let archived = events.filter((event) =>
      ["Approved", "Rejected", "Cancelled"].includes(getStatus(event))
    );

    if (selectedStatus !== "All") {
      archived = archived.filter(
        (event) => getStatus(event) === selectedStatus
      );
    }

    renderList(
      document.querySelector("#archive-list"),
      archived,
      "archive",
      "Seçilen filtreye uygun sonuçlanmış etkinlik bulunmuyor."
    );

    const count = document.querySelector("#archive-count");

    if (count) {
      count.textContent = `${archived.length} etkinlik listeleniyor.`;
    }
  }

  async function loadEvents() {
    try {
      const data = await api("/api/events");
      const events = Array.isArray(data.events) ? data.events : [];

      if (role === "coordinator") {
        renderCoordinator(events);
      } else {
        renderList(
          document.querySelector("#events"),
          events,
          "representative",
          "Kulübünüz için etkinlik bulunmuyor."
        );
      }
    } catch (error) {
      showMessage(error.message || "Etkinlikler yüklenemedi.");
    }
  }

  async function loadEventFormOptions() {
    const form = document.querySelector("#event-form");
    if (!form) return;

    const clubInput = document.querySelector("#event-club-name");
    const typeSelect = document.querySelector("#event-type-id");
    const submitButton = form.querySelector('button[type="submit"]');

    if (submitButton) submitButton.disabled = true;

    try {
      const [clubData, typeData] = await Promise.all([
        api("/api/my-club"),
        api("/api/event-types"),
      ]);

      const club = clubData.club;

      if (!club || !club.ClubID || !club.ClubName) {
        throw new Error(
          "Hesabınıza bağlı aktif temsilci kulübü bulunamadı."
        );
      }

      clubInput.value = club.ClubName;

      typeSelect.replaceChildren();

      const placeholder = document.createElement("option");
      placeholder.value = "";
      placeholder.textContent = "Etkinlik türü seçin";
      typeSelect.append(placeholder);

      const eventTypes = Array.isArray(typeData.eventTypes)
        ? typeData.eventTypes
        : [];

      eventTypes
        .filter((type) => type.IsActive === true)
        .forEach((type) => {
          const option = document.createElement("option");
          option.value = String(type.EventTypeID);
          option.textContent = type.EventTypeName;
          typeSelect.append(option);
        });

      if (typeSelect.options.length === 1) {
        throw new Error("Aktif etkinlik türü bulunamadı.");
      }
    } catch (error) {
      clubInput.value = "Kulüp bilgisi yüklenemedi";
      showMessage(error.message || "Etkinlik formu yüklenemedi.");
      throw error;
    } finally {
      if (submitButton) submitButton.disabled = false;
    }
  }

  const statusFilter = document.querySelector("#status-filter");

  if (statusFilter) {
    statusFilter.addEventListener("change", loadEvents);
  }

  const eventForm = document.querySelector("#event-form");

  if (eventForm) {
    loadEventFormOptions().catch(() => {
      const button = eventForm.querySelector('button[type="submit"]');
      if (button) button.disabled = true;
    });

    eventForm.addEventListener("submit", async (event) => {
      event.preventDefault();

      const form = event.currentTarget;
      const submitButton = form.querySelector('button[type="submit"]');
      const fields = Object.fromEntries(new FormData(form));

      const dateWithSeconds = (value) =>
        value && value.length === 16 ? `${value}:00` : value;

      if (submitButton) submitButton.disabled = true;

      try {
        const start = new Date(fields.startDateTime);
        const end = new Date(fields.endDateTime);
        const eventTypeId = Number(fields.eventTypeId);
        const expected = Number(fields.expectedParticipants);

        if (!Number.isInteger(eventTypeId) || eventTypeId < 1) {
          throw new Error("Lütfen bir etkinlik türü seçin.");
        }

        if (
          Number.isNaN(start.getTime()) ||
          Number.isNaN(end.getTime()) ||
          end <= start
        ) {
          throw new Error(
            "Bitiş zamanı başlangıç zamanından sonra olmalıdır."
          );
        }

        if (!Number.isInteger(expected) || expected < 1) {
          throw new Error(
            "Beklenen katılımcı sayısı en az 1 olmalıdır."
          );
        }

        await api("/api/events", "POST", {
          eventTypeId,
          title: fields.title.trim(),
          description: fields.description.trim(),
          expectedParticipants: expected,
          startDateTime: dateWithSeconds(fields.startDateTime),
          endDateTime: dateWithSeconds(fields.endDateTime),
        });

        form.reset();
        await loadEventFormOptions();
        showMessage("Etkinlik taslağı oluşturuldu.");
        await loadEvents();
      } catch (error) {
        showMessage(error.message || "Taslak oluşturulamadı.");
      } finally {
        if (submitButton) submitButton.disabled = false;
      }
    });
  }

  loadEvents();
})();
