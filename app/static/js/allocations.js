(() => {
  const token = document.querySelector('meta[name="csrf-token"]').content;
  const message = document.querySelector("#message");
  const api = async (url, method = "GET", body) => {
    const headers = { Accept: "application/json" }, options = { method, headers };
    if (body !== undefined) { headers["Content-Type"] = "application/json"; headers["X-CSRF-Token"] = token; options.body = JSON.stringify(body); }
    const response = await fetch(url, options), data = await response.json(); if (!response.ok) throw new Error(data.error || "İstek başarısız."); return data;
  };
  async function load() {
    try {
      const [halls, equipment, allocations, equipmentAllocations] = await Promise.all([api("/api/resources/halls"), api("/api/resources/equipment"), api("/api/resources/allocations"), api("/api/resources/equipment-allocations")]);
      document.querySelector("#halls").replaceChildren(...halls.halls.map((x) => { const li = document.createElement("li"); li.textContent = `${x.HallName} · ${x.Capacity} kişi · #${x.HallID}`; return li; }));
      document.querySelector("#equipment").replaceChildren(...equipment.equipment.map((x) => { const li = document.createElement("li"); li.textContent = `${x.EquipmentName} · ${x.Quantity - x.OutOfServiceQuantity} kullanılabilir · #${x.EquipmentID}`; return li; }));
      document.querySelector("#allocations").replaceChildren(...allocations.allocations.map((x) => { const li = document.createElement("li"); li.textContent = `${x.Title} · ${x.HallName} · ${x.AllocationStatus}`; return li; }));
      document.querySelector("#equipment-allocations").replaceChildren(...equipmentAllocations.allocations.map((x) => { const li = document.createElement("li"); li.textContent = `${x.Title} · ${x.EquipmentName} · ${x.Quantity} adet · ${x.AllocationStatus}`; return li; }));
    } catch (e) { message.textContent = e.message; }
  }
  document.querySelector("#hall-form").addEventListener("submit", async (event) => { event.preventDefault(); const d = Object.fromEntries(new FormData(event.currentTarget)); try { await api(`/api/events/${d.eventId}/hall`, "POST", { hallId: Number(d.hallId) }); message.textContent = "Salon tahsis edildi."; await load(); } catch (e) { message.textContent = e.message; } });
  document.querySelector("#equipment-form").addEventListener("submit", async (event) => { event.preventDefault(); const d = Object.fromEntries(new FormData(event.currentTarget)); try { await api(`/api/events/${d.eventId}/equipment`, "POST", { equipmentId: Number(d.equipmentId), quantity: Number(d.quantity) }); message.textContent = "Ekipman tahsis edildi."; await load(); } catch (e) { message.textContent = e.message; } });
  load();
})();
