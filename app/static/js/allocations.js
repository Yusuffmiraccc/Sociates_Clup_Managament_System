
(() => {
    "use strict";

    const token =
        document.querySelector('meta[name="csrf-token"]')?.content || "";

    const message = document.querySelector("#message");

    // --------------------------------------------------
    // Yardımcı fonksiyonlar
    // --------------------------------------------------

    function setMessage(text) {
        message.textContent = text || "";
    }

    function getField(object, ...keys) {
        for (const key of keys) {
            if (
                object &&
                object[key] !== undefined &&
                object[key] !== null
            ) {
                return object[key];
            }
        }

        return undefined;
    }

    function toNumber(value) {
        const number = Number(value);
        return Number.isFinite(number) ? number : 0;
    }

    function isActive(value) {
        if (typeof value === "boolean") return value;
        if (typeof value === "number") return value === 1;

        if (typeof value === "string") {
            return [
                "true",
                "1",
                "yes",
                "active",
                "aktif"
            ].includes(value.trim().toLowerCase());
        }

        return false;
    }

    function getArray(data, key) {
        if (Array.isArray(data)) return data;
        if (Array.isArray(data?.[key])) return data[key];
        if (Array.isArray(data?.data)) return data.data;

        return [];
    }

    function addOption(select, value, text) {
        const option = document.createElement("option");

        option.value = String(value);
        option.textContent = text;

        select.appendChild(option);
    }

    function showMessage(container, text) {
        const paragraph = document.createElement("p");
        paragraph.textContent = text;

        container.replaceChildren(paragraph);
    }

    // --------------------------------------------------
    // API
    // --------------------------------------------------

    async function api(url, method = "GET", body) {
        const headers = {
            Accept: "application/json"
        };

        const options = {
            method,
            headers
        };

        if (body !== undefined) {
            headers["Content-Type"] = "application/json";
            headers["X-CSRF-Token"] = token;

            options.body = JSON.stringify(body);
        }

        const response = await fetch(url, options);
        const responseText = await response.text();

        let data = {};

        if (responseText) {
            try {
                data = JSON.parse(responseText);
            } catch {
                throw new Error(
                    `Sunucu geçerli JSON döndürmedi. HTTP ${response.status}`
                );
            }
        }

        if (!response.ok) {
            throw new Error(
                data.error ||
                data.message ||
                `İstek başarısız. HTTP ${response.status}`
            );
        }

        return data;
    }

    // --------------------------------------------------
    // Kart oluşturma
    // --------------------------------------------------

    function createCard(title, value, description) {
        const card = document.createElement("article");
        card.className = "card";

        const heading = document.createElement("span");
        heading.textContent = title;

        const mainValue = document.createElement("strong");
        mainValue.textContent = String(value);

        const detail = document.createElement("small");
        detail.textContent = description;

        card.append(heading, mainValue, detail);

        return card;
    }

    // --------------------------------------------------
    // Etkinlik açılır listeleri
    // --------------------------------------------------

    function getEventStatus(event) {
        const status = getField(
            event,
            "Status",
            "status",
            "ApplicationStatus",
            "applicationStatus",
            "ApprovalStatus",
            "approvalStatus"
        );

        return typeof status === "string"
            ? status.trim().toLowerCase()
            : "";
    }

    function isSelectableEvent(event) {
        // Taslak etkinlikler de listede görünsün. İptal ve reddedilmiş
        // kayıtları kaynak/iş akışı kuralları gereği seçime açmıyoruz.
        return [
            "draft",
            "submitted",
            "approved",
            "taslak",
            "gönderildi",
            "gonderildi",
            "onaylandı",
            "onaylandi"
        ].includes(getEventStatus(event));
    }

    function renderEventOptions(events) {
        const selectableEvents = events.filter(isSelectableEvent);

        const selectors = [
            document.querySelector("#hall-event-select"),
            document.querySelector("#equipment-event-select")
        ];

        selectors.forEach((select) => {
            select.replaceChildren();

            addOption(
                select,
                "",
                selectableEvents.length
                    ? "Etkinlik seçiniz..."
                    : "Uygun etkinlik bulunamadı"
            );

            selectableEvents.forEach((event) => {
                const eventId = getField(
                    event,
                    "EventID",
                    "eventId",
                    "event_id"
                );

                if (eventId === undefined) return;

                const title = getField(
                    event,
                    "Title",
                    "title",
                    "EventName",
                    "eventName"
                ) || "Başlıksız etkinlik";

                const club = getField(event, "ClubName", "clubName");
                const status = getField(event, "Status", "status") || "Durum bilinmiyor";
                const label = [
                    club ? `${title} — ${club}` : title,
                    `[${status}]`
                ].join(" ");

                addOption(select, eventId, label);
            });

            select.disabled = selectableEvents.length === 0;
        });
    }

    // --------------------------------------------------
    // Salon kartları ve salon seçimi
    // --------------------------------------------------

    function renderHalls(halls) {
        const container = document.querySelector("#halls");

        if (!halls.length) {
            showMessage(container, "Kayıtlı salon bulunamadı.");
            return;
        }

        const cards = halls.map((hall) => {
            const name = getField(
                hall,
                "HallName",
                "hallName",
                "hall_name"
            ) || "İsimsiz salon";

            const capacity = toNumber(
                getField(hall, "Capacity", "capacity")
            );

            const activeValue = getField(
                hall,
                "IsActive",
                "isActive",
                "is_active"
            );

            const status = activeValue === undefined
                ? "Durum bilgisi yok"
                : isActive(activeValue)
                    ? "Aktif salon"
                    : "Pasif salon";

            return createCard(
                name,
                `${capacity} kişi`,
                status
            );
        });

        container.replaceChildren(...cards);
    }

    function renderHallOptions(halls) {
        const select = document.querySelector("#hall-select");

        select.replaceChildren();

        const activeHalls = halls.filter((hall) => {
            const active = getField(
                hall,
                "IsActive",
                "isActive",
                "is_active"
            );

            // API aktiflik alanını döndürmüyorsa
            // mevcut kayıtları burada elemeden geçir.
            return active === undefined || isActive(active);
        });

        addOption(
            select,
            "",
            activeHalls.length
                ? "Salon seçiniz..."
                : "Aktif salon bulunamadı"
        );

        activeHalls.forEach((hall) => {
            const id = getField(
                hall,
                "HallID",
                "hallId",
                "hall_id"
            );

            if (id === undefined) return;

            const name = getField(
                hall,
                "HallName",
                "hallName",
                "hall_name"
            ) || "İsimsiz salon";

            const capacity = toNumber(
                getField(hall, "Capacity", "capacity")
            );

            addOption(
                select,
                id,
                `${name} — ${capacity} kişi`
            );
        });

        select.disabled = select.options.length <= 1;
    }

    // --------------------------------------------------
    // Ekipman kartları ve ekipman seçimi
    // --------------------------------------------------

    function getAvailableQuantity(item) {
        const quantity = toNumber(
            getField(item, "Quantity", "quantity")
        );

        const outOfService = toNumber(
            getField(
                item,
                "OutOfServiceQuantity",
                "outOfServiceQuantity",
                "out_of_service_quantity"
            )
        );

        return Math.max(0, quantity - outOfService);
    }

    function renderEquipment(equipment) {
        const container = document.querySelector("#equipment");

        if (!equipment.length) {
            showMessage(container, "Kayıtlı ekipman bulunamadı.");
            return;
        }

        const cards = equipment.map((item) => {
            const name = getField(
                item,
                "EquipmentName",
                "equipmentName",
                "equipment_name"
            ) || "İsimsiz ekipman";

            const available = getAvailableQuantity(item);

            const activeValue = getField(
                item,
                "IsActive",
                "isActive",
                "is_active"
            );

            const status = activeValue === undefined
                ? "Kullanılabilir"
                : isActive(activeValue)
                    ? "Aktif ekipman"
                    : "Pasif ekipman";

            return createCard(
                name,
                `${available} adet`,
                status
            );
        });

        container.replaceChildren(...cards);
    }

    function renderEquipmentOptions(equipment) {
        const select = document.querySelector("#equipment-select");

        select.replaceChildren();

        const availableEquipment = equipment.filter((item) => {
            const active = getField(
                item,
                "IsActive",
                "isActive",
                "is_active"
            );

            return (
                getAvailableQuantity(item) > 0 &&
                (active === undefined || isActive(active))
            );
        });

        addOption(
            select,
            "",
            availableEquipment.length
                ? "Ekipman seçiniz..."
                : "Kullanılabilir ekipman bulunamadı"
        );

        availableEquipment.forEach((item) => {
            const id = getField(
                item,
                "EquipmentID",
                "equipmentId",
                "equipment_id"
            );

            if (id === undefined) return;

            const name = getField(
                item,
                "EquipmentName",
                "equipmentName",
                "equipment_name"
            ) || "İsimsiz ekipman";

            addOption(
                select,
                id,
                `${name} — ${getAvailableQuantity(item)} kullanılabilir`
            );
        });

        select.disabled = select.options.length <= 1;
    }

    // --------------------------------------------------
    // Tahsis listeleri
    // --------------------------------------------------

    function renderList(selector, items, formatter) {
        const list = document.querySelector(selector);

        list.replaceChildren();

        if (!items.length) {
            const li = document.createElement("li");
            li.textContent = "Kayıt bulunamadı.";
            list.appendChild(li);
            return;
        }

        items.forEach((item) => {
            const li = document.createElement("li");
            li.textContent = formatter(item);
            list.appendChild(li);
        });
    }

    async function loadAllocations() {
        const requests = [
            {
                url: "/api/resources/allocations",
                selector: "#allocations",
                format: (item) => [
                    getField(item, "Title", "title"),
                    getField(item, "HallName", "hallName"),
                    getField(
                        item,
                        "AllocationStatus",
                        "allocationStatus"
                    )
                ].filter(Boolean).join(" · ")
            },
            {
                url: "/api/resources/equipment-allocations",
                selector: "#equipment-allocations",
                format: (item) => [
                    getField(item, "Title", "title"),
                    getField(item, "EquipmentName", "equipmentName"),
                    `${toNumber(
                        getField(item, "Quantity", "quantity")
                    )} adet`,
                    getField(
                        item,
                        "AllocationStatus",
                        "allocationStatus"
                    )
                ].filter(Boolean).join(" · ")
            }
        ];

        await Promise.all(requests.map(async (request) => {
            try {
                const result = await api(request.url);

                renderList(
                    request.selector,
                    getArray(result, "allocations"),
                    request.format
                );
            } catch (error) {
                console.error(
                    `Tahsis listesi yüklenemedi: ${request.url}`,
                    error
                );

                const list = document.querySelector(request.selector);
                const li = document.createElement("li");

                li.textContent = "Tahsis bilgileri yüklenemedi.";
                list.replaceChildren(li);
            }
        }));
    }

    // --------------------------------------------------
    // Verileri yükleme
    // --------------------------------------------------

    async function loadResources() {
        const results = await Promise.allSettled([
            api("/api/events"),
            api("/api/resources/halls"),
            api("/api/resources/equipment")
        ]);

        // Etkinlikler
        if (results[0].status === "fulfilled") {
            const events = getArray(
                results[0].value,
                "events"
            );

            renderEventOptions(events);
        } else {
            console.error(
                "Etkinlikler yüklenemedi:",
                results[0].reason
            );

            [
                "#hall-event-select",
                "#equipment-event-select"
            ].forEach((selector) => {
                const select = document.querySelector(selector);

                select.replaceChildren();
                addOption(select, "", "Etkinlikler yüklenemedi");
                select.disabled = true;
            });
        }

        // Salonlar
        if (results[1].status === "fulfilled") {
            const halls = getArray(
                results[1].value,
                "halls"
            );

            renderHalls(halls);
            renderHallOptions(halls);
        } else {
            console.error(
                "Salonlar yüklenemedi:",
                results[1].reason
            );

            showMessage(
                document.querySelector("#halls"),
                "Salonlar yüklenemedi."
            );

            const select = document.querySelector("#hall-select");

            select.replaceChildren();
            addOption(select, "", "Salonlar yüklenemedi");
            select.disabled = true;
        }

        // Ekipmanlar
        if (results[2].status === "fulfilled") {
            const equipment = getArray(
                results[2].value,
                "equipment"
            );

            renderEquipment(equipment);
            renderEquipmentOptions(equipment);
        } else {
            console.error(
                "Ekipmanlar yüklenemedi:",
                results[2].reason
            );

            showMessage(
                document.querySelector("#equipment"),
                "Ekipmanlar yüklenemedi."
            );

            const select =
                document.querySelector("#equipment-select");

            select.replaceChildren();
            addOption(select, "", "Ekipmanlar yüklenemedi");
            select.disabled = true;
        }
    }

    async function load() {
        await Promise.all([
            loadResources(),
            loadAllocations()
        ]);
    }

    // --------------------------------------------------
    // Salon tahsisi
    // --------------------------------------------------

    document
        .querySelector("#hall-form")
        .addEventListener("submit", async (event) => {
            event.preventDefault();

            const form = event.currentTarget;
            const data = Object.fromEntries(new FormData(form));

            const eventId = Number(data.eventId);
            const hallId = Number(data.hallId);

            if (!eventId || !hallId) {
                setMessage(
                    "Lütfen bir etkinlik ve salon seçin."
                );
                return;
            }

            try {
                await api(
                    `/api/events/${eventId}/hall`,
                    "POST",
                    { hallId }
                );

                setMessage("Salon tahsis edildi.");

                form.reset();

                await load();
            } catch (error) {
                setMessage(
                    error.message || "Salon tahsis edilemedi."
                );
            }
        });

    // --------------------------------------------------
    // Ekipman tahsisi
    // --------------------------------------------------

    document
        .querySelector("#equipment-form")
        .addEventListener("submit", async (event) => {
            event.preventDefault();

            const form = event.currentTarget;
            const data = Object.fromEntries(new FormData(form));

            const eventId = Number(data.eventId);
            const equipmentId = Number(data.equipmentId);
            const quantity = Number(data.quantity);

            if (
                !eventId ||
                !equipmentId ||
                !Number.isInteger(quantity) ||
                quantity < 1
            ) {
                setMessage(
                    "Lütfen etkinlik, ekipman ve geçerli bir adet seçin."
                );
                return;
            }

            try {
                await api(
                    `/api/events/${eventId}/equipment`,
                    "POST",
                    {
                        equipmentId,
                        quantity
                    }
                );

                setMessage("Ekipman tahsis edildi.");

                form.reset();

                await load();
            } catch (error) {
                setMessage(
                    error.message || "Ekipman tahsis edilemedi."
                );
            }
        });

    // Sayfa açıldığında verileri yükle.
    load();
})();
