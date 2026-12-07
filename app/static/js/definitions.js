(() => {
  const message = document.querySelector("#message");
  const token = document.querySelector('meta[name="csrf-token"]').content;
  const api = async (url, method = "GET", body) => {
    const headers = { Accept: "application/json" };
    const options = { method, headers };
    if (body !== undefined) {
      headers["Content-Type"] = "application/json";
      headers["X-CSRF-Token"] = token;
      options.body = JSON.stringify(body);
    }
    const response = await fetch(url, options);
    const data = await response.json();
    if (!response.ok) throw new Error(data.error || "İstek başarısız.");
    return data;
  };
  const show = (text) => { message.textContent = text || ""; };
  const li = (text, action, label) => {
    const item = document.createElement("li");
    item.append(document.createTextNode(text + " "));
    if (action) { const button = document.createElement("button"); button.type = "button"; button.textContent = label; button.addEventListener("click", action); item.append(button); }
    return item;
  };
  async function load() {
    try {
      const [clubs, types, halls, equipment] = await Promise.all([
        api("/api/clubs"), api("/api/event-types"), api("/api/resources/halls"), api("/api/resources/equipment"),
      ]);
      document.querySelector("#clubs").replaceChildren(...clubs.clubs.map((club) => li(`${club.ClubName} · ${club.IsActive ? "Aktif" : "Pasif"} · #${club.ClubID}`, async () => {
        const name = prompt("Kulüp adı", club.ClubName); if (name === null || !name.trim()) return;
        try { await api(`/api/clubs/${club.ClubID}`, "PATCH", { clubName: name, description: club.Description, foundedDate: club.FoundedDate || "", advisorName: club.AdvisorName || "", isActive: Boolean(club.IsActive) }); show("Kulüp güncellendi."); await load(); } catch (e) { show(e.message); }
      }, "Adı düzenle")));
      document.querySelector("#event-types").replaceChildren(...types.eventTypes.map((type) => li(`${type.EventTypeName} · #${type.EventTypeID}`, async () => {
        const name = prompt("Etkinlik türü", type.EventTypeName); if (name === null || !name.trim()) return;
        try { await api(`/api/event-types/${type.EventTypeID}`, "PATCH", { eventTypeName: name, description: type.Description, isActive: Boolean(type.IsActive) }); show("Etkinlik türü güncellendi."); await load(); } catch (e) { show(e.message); }
      }, "Düzenle")));
      document.querySelector("#halls").replaceChildren(...halls.halls.map((hall) => li(`${hall.HallName} · ${hall.Capacity} kişi · #${hall.HallID}`, async () => {
        const name = prompt("Salon adı", hall.HallName); if (name === null || !name.trim()) return;
        try { await api("/api/resources/halls", "POST", { hallId: hall.HallID, hallName: name, capacity: Number(hall.Capacity), location: hall.Location, isActive: Boolean(hall.IsActive) }); show("Salon güncellendi."); await load(); } catch (e) { show(e.message); }
      }, "Düzenle")));
      document.querySelector("#equipment").replaceChildren(...equipment.equipment.map((item) => li(`${item.EquipmentName} · toplam ${item.Quantity}, servis dışı ${item.OutOfServiceQuantity} · #${item.EquipmentID}`, async () => {
        const name = prompt("Ekipman adı", item.EquipmentName); if (name === null || !name.trim()) return;
        try { await api("/api/resources/equipment", "POST", { equipmentId: item.EquipmentID, equipmentName: name, quantity: Number(item.Quantity), outOfServiceQuantity: Number(item.OutOfServiceQuantity), description: item.Description, isActive: Boolean(item.IsActive) }); show("Ekipman güncellendi."); await load(); } catch (e) { show(e.message); }
      }, "Düzenle")));
    } catch (error) { show(error.message); }
  }
  document.querySelector("#club-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const data = Object.fromEntries(new FormData(event.currentTarget));
    try { await api("/api/clubs", "POST", { ...data, foundedDate: data.foundedDate || null }); event.currentTarget.reset(); show("Kulüp oluşturuldu."); await load(); } catch (e) { show(e.message); }
  });
  document.querySelector("#membership-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const data = Object.fromEntries(new FormData(event.currentTarget));
    try {
      await api(`/api/clubs/${data.clubId}/members/${data.userId}`, "PUT", { membershipType: data.membershipType, isActive: event.currentTarget.elements.isActive.checked });
      const result = await api(`/api/clubs/${data.clubId}/members`);
      document.querySelector("#members").replaceChildren(...result.members.map((member) => li(`${member.FullName} · ${member.MembershipType} · ${member.IsActive ? "Aktif" : "Pasif"}`)));
      show("Üyelik kaydedildi.");
    } catch (e) { show(e.message); }
  });
  document.querySelector("#event-type-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const data = Object.fromEntries(new FormData(event.currentTarget));
    try { await api("/api/event-types", "POST", data); event.currentTarget.reset(); show("Etkinlik türü eklendi."); await load(); } catch (e) { show(e.message); }
  });
  document.querySelector("#hall-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const d = Object.fromEntries(new FormData(event.currentTarget));
    try { await api("/api/resources/halls", "POST", { hallName: d.hallName, capacity: Number(d.capacity), location: d.location }); event.currentTarget.reset(); show("Salon eklendi."); await load(); } catch (e) { show(e.message); }
  });
  document.querySelector("#equipment-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const d = Object.fromEntries(new FormData(event.currentTarget));
    try { await api("/api/resources/equipment", "POST", { equipmentName: d.equipmentName, quantity: Number(d.quantity), outOfServiceQuantity: Number(d.outOfServiceQuantity || 0), description: d.description }); event.currentTarget.reset(); show("Ekipman eklendi."); await load(); } catch (e) { show(e.message); }
  });
  load();
})();
