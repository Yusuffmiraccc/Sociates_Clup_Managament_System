(() => {
  "use strict";

  const message = document.querySelector("#message");
  const csrfMeta = document.querySelector('meta[name="csrf-token"]');
  const token = csrfMeta?.content || "";

  const show = (text) => {
    if (message) message.textContent = text || "";
  };

  async function api(url, method = "GET", body) {
    const headers = { Accept: "application/json" };
    const options = { method, headers };

    if (body !== undefined) {
      headers["Content-Type"] = "application/json";
      if (token) headers["X-CSRF-Token"] = token;
      options.body = JSON.stringify(body);
    }

    const response = await fetch(url, options);
    const contentType = response.headers.get("content-type") || "";
    let data;

    if (contentType.includes("application/json")) {
      data = await response.json();
    } else {
      const text = await response.text();
      data = { error: text || `Sunucu JSON olmayan yanıt döndürdü (${response.status}).` };
    }

    if (!response.ok) {
      throw new Error(data?.error || data?.message || `İstek başarısız (HTTP ${response.status}).`);
    }

    return data;
  }

  const li = (text, action, label) => {
    const item = document.createElement("li");
    item.append(document.createTextNode(`${text} `));

    if (action) {
      const button = document.createElement("button");
      button.type = "button";
      button.textContent = label || "Düzenle";
      button.addEventListener("click", action);
      item.append(button);
    }

    return item;
  };

  function addTextField(form, labelText, name, value, options = {}) {
    const label = document.createElement("label");
    label.className = "club-editor-field";
    label.append(document.createTextNode(labelText));

    const input = document.createElement("input");
    input.type = options.type || "text";
    input.name = name;
    input.value = value == null ? "" : String(value);
    if (options.maxLength) input.maxLength = options.maxLength;
    if (options.required) input.required = true;
    if (options.min !== undefined) input.min = String(options.min);
    if (options.max !== undefined) input.max = String(options.max);
    if (options.step !== undefined) input.step = String(options.step);

    label.append(input);
    const actions = form.querySelector(".club-editor-actions");
    form.insertBefore(label, actions || null);
    return input;
  }

  function addCheckbox(form, labelText, name, checked) {
    const label = document.createElement("label");
    label.className = "club-editor-active";

    const input = document.createElement("input");
    input.type = "checkbox";
    input.name = name;
    input.checked = Boolean(checked);

    label.append(input, document.createTextNode(` ${labelText}`));
    const actions = form.querySelector(".club-editor-actions");
    form.insertBefore(label, actions || null);
    return input;
  }

  function createEditorDialog(titleText, onSubmit) {
    const dialog = document.createElement("dialog");
    dialog.className = "club-editor-dialog";

    const form = document.createElement("form");
    form.className = "club-editor-form";

    const title = document.createElement("h2");
    title.textContent = titleText;
    form.append(title);

    const actions = document.createElement("div");
    actions.className = "club-editor-actions";

    const cancelButton = document.createElement("button");
    cancelButton.type = "button";
    cancelButton.className = "button-secondary";
    cancelButton.textContent = "İptal";

    const saveButton = document.createElement("button");
    saveButton.type = "submit";
    saveButton.textContent = "Değişiklikleri Kaydet";

    actions.append(cancelButton, saveButton);
    form.append(actions);
    dialog.append(form);
    document.body.append(dialog);

    const close = () => {
      if (dialog.open) dialog.close();
      dialog.remove();
    };

    cancelButton.addEventListener("click", close);
    dialog.addEventListener("click", (event) => {
      if (event.target === dialog) close();
    });
    dialog.addEventListener("close", () => dialog.remove(), { once: true });

    form.addEventListener("submit", async (event) => {
      event.preventDefault();
      if (!form.reportValidity()) return;

      saveButton.disabled = true;
      cancelButton.disabled = true;
      saveButton.textContent = "Kaydediliyor...";

      try {
        const successMessage = await onSubmit(form);
        close();
        await load();
        if (successMessage) show(successMessage);
      } catch (error) {
        show(error?.message || "İşlem sırasında beklenmeyen bir hata oluştu.");
        saveButton.disabled = false;
        cancelButton.disabled = false;
        saveButton.textContent = "Değişiklikleri Kaydet";
      }
    });

    dialog.showModal();
    form.querySelector("input")?.focus();
    return form;
  }

  function dateInputValue(value) {
    if (!value) return "";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return "";
    // Yerel saat dilimi dönüşümünden kaynaklanan gün kaymasını önle.
    return `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, "0")}-${String(date.getUTCDate()).padStart(2, "0")}`;
  }

  function openClubEditor(club) {
    const form = createEditorDialog("Kulübü Düzenle", async (form) => {
      const data = Object.fromEntries(new FormData(form));
      const active = form.elements.isActive.checked;

      await api(`/api/clubs/${club.ClubID}`, "PATCH", {
        clubName: String(data.clubName || "").trim(),
        description: data.description || "",
        foundedDate: data.foundedDate || null,
        advisorName: data.advisorName || "",
        isActive: active,
      });
      return "Kulüp başarıyla güncellendi.";
    });

    addTextField(form, "Kulüp adı", "clubName", club.ClubName, { required: true, maxLength: 150 });
    addTextField(form, "Açıklama", "description", club.Description, { maxLength: 500 });
    addTextField(form, "Kuruluş tarihi", "foundedDate", dateInputValue(club.FoundedDate), { type: "date" });
    addTextField(form, "Danışman", "advisorName", club.AdvisorName, { maxLength: 150 });
    addCheckbox(form, "Kulüp aktif", "isActive", club.IsActive);
  }

  function openEventTypeEditor(type) {
    const form = createEditorDialog("Etkinlik Türünü Düzenle", async (form) => {
      const data = Object.fromEntries(new FormData(form));
      await api(`/api/event-types/${type.EventTypeID}`, "PATCH", {
        eventTypeName: String(data.eventTypeName || "").trim(),
        description: data.description || "",
        isActive: form.elements.isActive.checked,
      });
      return "Etkinlik türü güncellendi.";
    });

    addTextField(form, "Etkinlik türü adı", "eventTypeName", type.EventTypeName, { required: true, maxLength: 150 });
    addTextField(form, "Açıklama", "description", type.Description, { maxLength: 500 });
    addCheckbox(form, "Etkinlik türü aktif", "isActive", type.IsActive);
  }

  function openHallEditor(hall) {
    const form = createEditorDialog("Salon Bilgilerini Düzenle", async (form) => {
      const data = Object.fromEntries(new FormData(form));
      await api("/api/resources/halls", "POST", {
        hallId: hall.HallID,
        hallName: String(data.hallName || "").trim(),
        capacity: Number(data.capacity),
        location: data.location || "",
        isActive: form.elements.isActive.checked,
      });
      return "Salon güncellendi.";
    });

    addTextField(form, "Salon adı", "hallName", hall.HallName, { required: true, maxLength: 150 });
    addTextField(form, "Kapasite", "capacity", hall.Capacity, { type: "number", required: true, min: 1, step: 1 });
    addTextField(form, "Konum", "location", hall.Location, { maxLength: 250 });
    addCheckbox(form, "Salon aktif", "isActive", hall.IsActive);
  }

  function openEquipmentEditor(item) {
    const form = createEditorDialog("Ekipman Bilgilerini Düzenle", async (form) => {
      const data = Object.fromEntries(new FormData(form));
      await api("/api/resources/equipment", "POST", {
        equipmentId: item.EquipmentID,
        equipmentName: String(data.equipmentName || "").trim(),
        quantity: Number(data.quantity),
        outOfServiceQuantity: Number(data.outOfServiceQuantity),
        description: data.description || "",
        isActive: form.elements.isActive.checked,
      });
      return "Ekipman güncellendi.";
    });

    addTextField(form, "Ekipman adı", "equipmentName", item.EquipmentName, { required: true, maxLength: 150 });
    addTextField(form, "Toplam miktar", "quantity", item.Quantity, { type: "number", required: true, min: 0, step: 1 });
    addTextField(form, "Servis dışı miktar", "outOfServiceQuantity", item.OutOfServiceQuantity ?? 0, { type: "number", required: true, min: 0, step: 1 });
    addTextField(form, "Açıklama", "description", item.Description, { maxLength: 500 });
    addCheckbox(form, "Ekipman aktif", "isActive", item.IsActive);
  }

  async function load() {
    const results = await Promise.allSettled([
      api("/api/clubs"),
      api("/api/event-types"),
      api("/api/resources/halls"),
      api("/api/resources/equipment"),
    ]);

    const [clubsResult, typesResult, hallsResult, equipmentResult] = results;
    const errors = [];

    if (clubsResult.status === "fulfilled") {
      const clubs = clubsResult.value;
      const list = document.querySelector("#clubs");
      if (list) {
        list.replaceChildren(...(clubs.clubs || []).map((club) =>
          li(`${club.ClubName} · ${club.IsActive ? "Aktif" : "Pasif"} · #${club.ClubID}`, () => openClubEditor(club), "Düzenle")
        ));
        if (!(clubs.clubs || []).length) list.textContent = "Henüz kulüp kaydı yok.";
      }
    } else {
      errors.push(`Kulüpler: ${clubsResult.reason?.message || "yüklenemedi"}`);
    }

    if (typesResult.status === "fulfilled") {
      const types = typesResult.value;
      const list = document.querySelector("#event-types");
      if (list) {
        list.replaceChildren(...(types.eventTypes || []).map((type) =>
          li(`${type.EventTypeName} · #${type.EventTypeID}`, () => openEventTypeEditor(type), "Düzenle")
        ));
        if (!(types.eventTypes || []).length) list.textContent = "Henüz etkinlik türü kaydı yok.";
      }
    } else {
      errors.push(`Etkinlik türleri: ${typesResult.reason?.message || "yüklenemedi"}`);
    }

    if (hallsResult.status === "fulfilled") {
      const halls = hallsResult.value;
      const list = document.querySelector("#halls");
      if (list) {
        list.replaceChildren(...(halls.halls || []).map((hall) =>
          li(`${hall.HallName} · ${hall.Capacity} kişi · #${hall.HallID}`, () => openHallEditor(hall), "Düzenle")
        ));
        if (!(halls.halls || []).length) list.textContent = "Henüz salon kaydı yok.";
      }
    } else {
      errors.push(`Salonlar: ${hallsResult.reason?.message || "yüklenemedi"}`);
    }

    if (equipmentResult.status === "fulfilled") {
      const equipment = equipmentResult.value;
      const list = document.querySelector("#equipment");
      if (list) {
        list.replaceChildren(...(equipment.equipment || []).map((item) =>
          li(`${item.EquipmentName} · toplam ${item.Quantity}, servis dışı ${item.OutOfServiceQuantity} · #${item.EquipmentID}`, () => openEquipmentEditor(item), "Düzenle")
        ));
        if (!(equipment.equipment || []).length) list.textContent = "Henüz ekipman kaydı yok.";
      }
    } else {
      errors.push(`Ekipmanlar: ${equipmentResult.reason?.message || "yüklenemedi"}`);
    }

    if (errors.length) show(`Bazı bölümler yüklenemedi: ${errors.join(" | ")}`);
    else show("");
  }

  const clubForm = document.querySelector("#club-form");
  clubForm?.addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    try {
      await api("/api/clubs", "POST", { ...data, foundedDate: data.foundedDate || null });
      form.reset();
      show("Kulüp oluşturuldu.");
      await load();
    } catch (error) {
      show(error.message);
    }
  });

  /*const membershipForm = document.querySelector("#membership-form");
  membershipForm?.addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    try {
      await api(`/api/clubs/${data.clubId}/members/${data.userId}`, "PUT", {
        membershipType: data.membershipType,
        isActive: form.elements.isActive.checked,
      });
      const result = await api(`/api/clubs/${data.clubId}/members`);
      const membersList = document.querySelector("#members");
      if (membersList) {
        membersList.replaceChildren(...(result.members || []).map((member) =>
          li(`${member.FullName} · ${member.MembershipType} · ${member.IsActive ? "Aktif" : "Pasif"}`)
        ));
      }
      show("Üyelik kaydedildi.");
    } catch (error) {
      show(error.message);
    }
  });*/

  async function loadMembers(clubId) {
    const membersList = document.querySelector("#members");

    if (!membersList || !clubId || !/^\d+$/.test(String(clubId))) {
      return;
    }

    const result = await api(`/api/clubs/${clubId}/members`);

    membersList.replaceChildren(
      ...(result.members || []).map((member) =>
        li(
          `${member.FullName} · ${member.MembershipType} · ${
            member.IsActive ? "Aktif" : "Pasif"
          }`
        )
      )
    );

    if (!(result.members || []).length) {
      membersList.textContent = "Bu kulüpte henüz üye yok.";
    }
  }

  const membershipForm = document.querySelector("#membership-form");

  if (membershipForm) {
    const clubIdInput = membershipForm.elements.clubId;
    const savedClubId = localStorage.getItem(
      "societas.lastMembershipClubId"
    );

    // Son görüntülenen kulübü yenileme sonrasında geri yükle.
    if (savedClubId && !clubIdInput.value) {
      clubIdInput.value = savedClubId;
    }

    // Kulüp numarası değiştiğinde üyeleri yeniden yükle.
    clubIdInput.addEventListener("change", async () => {
      const clubId = clubIdInput.value.trim();

      if (!clubId) return;

      localStorage.setItem("societas.lastMembershipClubId", clubId);

      try {
        await loadMembers(clubId);
      } catch (error) {
        show(error.message);
      }
    });

    // Sayfa açıldığında önceki kulübün üyelerini yükle.
    if (clubIdInput.value) {
      loadMembers(clubIdInput.value).catch((error) => {
        show(error.message);
      });
    }

    membershipForm.addEventListener("submit", async (event) => {
      event.preventDefault();

      const form = event.currentTarget;
      const data = Object.fromEntries(new FormData(form));
      const clubId = data.clubId.trim();

      try {
        await api(`/api/clubs/${clubId}/members/${data.userId}`, "PUT", {
          membershipType: data.membershipType,
          isActive: form.elements.isActive.checked,
        });

        localStorage.setItem(
          "societas.lastMembershipClubId",
          clubId
        );

        await loadMembers(clubId);
        show("Üyelik kaydedildi.");
      } catch (error) {
        show(error.message);
      }
    });
  }

  const eventTypeForm = document.querySelector("#event-type-form");
  eventTypeForm?.addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    try {
      await api("/api/event-types", "POST", data);
      form.reset();
      show("Etkinlik türü eklendi.");
      await load();
    } catch (error) {
      show(error.message);
    }
  });

  const hallForm = document.querySelector("#hall-form");
  hallForm?.addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    try {
      await api("/api/resources/halls", "POST", {
        hallName: data.hallName,
        capacity: Number(data.capacity),
        location: data.location,
      });
      form.reset();
      show("Salon eklendi.");
      await load();
    } catch (error) {
      show(error.message);
    }
  });

  const equipmentForm = document.querySelector("#equipment-form");
  equipmentForm?.addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    try {
      await api("/api/resources/equipment", "POST", {
        equipmentName: data.equipmentName,
        quantity: Number(data.quantity),
        outOfServiceQuantity: Number(data.outOfServiceQuantity || 0),
        description: data.description,
      });
      form.reset();
      show("Ekipman eklendi.");
      await load();
    } catch (error) {
      show(error.message);
    }
  });

  load();
})();
