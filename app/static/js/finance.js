(() => {
  "use strict";

  const roles = (() => {
    try { return JSON.parse(document.body.dataset.roles || "[]"); }
    catch { return []; }
  })();
  const isFinance = roles.includes("Financial Officer");
  const isRepresentative = roles.includes("Club Representative");
  const message = document.querySelector("#finance-message");
  const budgetForm = document.querySelector("#budget-form");
  const budgetClub = document.querySelector("#budget-club");
  const budgetList = document.querySelector("#budget-list");
  const expenseForm = document.querySelector("#expense-form");
  const expenseEvent = document.querySelector("#expense-event");
  const expenseList = document.querySelector("#expense-list");
  const paymentForm = document.querySelector("#payment-form");
  const paymentSelect = document.querySelector("#payment-expense");
  const paymentAmount = document.querySelector("#payment-amount");
  const paymentDate = document.querySelector("#payment-date");
  const paymentRemaining = document.querySelector("#payment-remaining");
  const paymentList = document.querySelector("#payment-list");

  const formData = (form) => Object.fromEntries(new FormData(form).entries());
  const asNumber = (value) => {
    const n = Number(value);
    return Number.isFinite(n) ? n : 0;
  };
  const money = (value) => asNumber(value).toLocaleString("tr-TR", {
    minimumFractionDigits: 2, maximumFractionDigits: 2
  }) + " TL";
  const token = () => document.querySelector('meta[name="csrf-token"]')?.content || "";
  const localDate = () => {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, "0")}-${String(now.getDate()).padStart(2, "0")}`;
  };

  async function api(path, options = {}) {
    const response = await fetch(`/api/finance${path}`, {
      ...options,
      headers: {
        Accept: "application/json",
        ...(options.body ? { "Content-Type": "application/json" } : {}),
        ...(options.method ? { "X-CSRF-Token": token() } : {}),
        ...options.headers
      }
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(data.error || "Finans işlemi başarısız.");
    return data;
  }

  function item(text) {
    const li = document.createElement("li");
    li.textContent = text;
    return li;
  }

  function statusLabel(status) {
    return ({
      Draft: "Taslak",
      Pending: "İncelemede",
      Approved: "Onaylandı",
      Rejected: "Reddedildi",
      Paid: "Ödendi",
      PartiallyPaid: "Kısmi ödeme",
      Unpaid: "Ödenmedi"
    })[status] || status || "Bilinmiyor";
  }

  function paymentState(expense) {
    const amount = asNumber(expense.Amount);
    const paid = asNumber(expense.PaidTotal);
    if (paid <= 0) return { status: "Unpaid", remaining: amount };
    if (paid + 0.005 >= amount) return { status: "Paid", remaining: 0 };
    return { status: "PartiallyPaid", remaining: Math.max(0, amount - paid) };
  }

  const loadErrors = new Map();
  function renderLoadErrors() {
    if (!message) return;
    message.textContent = [...loadErrors.values()].filter(Boolean).join(" · ");
  }

  async function loadBudgetClubs() {
    if (!isFinance || !budgetClub) return;
    try {
      const data = await api("/clubs");
      const clubs = Array.isArray(data.clubs) ? data.clubs : [];
      budgetClub.replaceChildren(new Option("Kulüp seçin", ""));
      for (const club of clubs) {
        budgetClub.add(new Option(`${club.ClubName} · #${club.ClubID}`, club.ClubID));
      }
      if (!clubs.length) budgetClub.replaceChildren(new Option("Aktif kulüp bulunamadı", ""));
      loadErrors.delete("clubs");
    } catch (error) {
      budgetClub.replaceChildren(new Option("Kulüpler yüklenemedi", ""));
      loadErrors.set("clubs", `Kulüpler yüklenemedi: ${error.message}`);
    }
    renderLoadErrors();
  }

  async function loadRepresentativeEvents() {
    if (!isRepresentative || !expenseEvent) return;
    try {
      const data = await api("/events");
      const events = Array.isArray(data.events) ? data.events : [];
      expenseEvent.replaceChildren(new Option("Etkinlik seçin", ""));
      for (const event of events) {
        const dateText = event.StartDateTime ? new Date(event.StartDateTime).toLocaleDateString("tr-TR") : "";
        expenseEvent.add(new Option(
          `#${event.EventID} · ${event.Title}${dateText ? " · " + dateText : ""}`,
          event.EventID
        ));
      }
      if (!events.length) expenseEvent.replaceChildren(new Option("Kulübünüzde gider talebi oluşturulabilecek onaylı etkinlik yok", ""));
      loadErrors.delete("events");
    } catch (error) {
      expenseEvent.replaceChildren(new Option("Etkinlikler yüklenemedi", ""));
      loadErrors.set("events", `Etkinlikler yüklenemedi: ${error.message}`);
    }
    renderLoadErrors();
  }

  function renderBudget(budget) {
    return item(`${budget.ClubName} · ${budget.AcademicYear}: ${money(budget.BudgetAmount)} · kullanılabilir ${money(budget.AvailableBudget)}`);
  }

  function renderExpense(expense) {
    const li = document.createElement("li");
    const state = paymentState(expense);
    const heading = document.createElement("strong");
    heading.textContent = `Gider #${expense.ExpenseRequestID} · ${expense.EventTitle || "Etkinlik"}`;
    const details = document.createElement("p");
    details.textContent = `${expense.ExpenseType} · Talep: ${money(expense.Amount)} · Onay durumu: ${statusLabel(expense.Status)}`;
    const payment = document.createElement("p");
    payment.textContent = `Ödeme durumu: ${statusLabel(state.status)} · Ödenen: ${money(expense.PaidTotal)} · Kalan: ${money(state.remaining)}`;
    li.append(heading, details, payment);
    if (expense.Description) {
      const description = document.createElement("p");
      description.textContent = `Açıklama: ${expense.Description}`;
      li.append(description);
    }

    if (isRepresentative && expense.Status === "Draft") {
      const submit = document.createElement("button");
      submit.type = "button";
      submit.textContent = "İncelemeye gönder";
      submit.dataset.expenseId = expense.ExpenseRequestID;
      submit.dataset.decision = "submit";
      li.append(submit);
    }
    if (isFinance && expense.Status === "Pending") {
      for (const decision of ["approve", "reject"]) {
        const button = document.createElement("button");
        button.type = "button";
        button.dataset.expenseId = expense.ExpenseRequestID;
        button.dataset.decision = decision;
        button.textContent = decision === "approve" ? "Onayla" : "Reddet";
        li.append(" ", button);
      }
    }
    return li;
  }

  function renderPayment(payment) {
    return item(`Ödeme #${payment.PaymentID} · Gider #${payment.ExpenseRequestID} · ${money(payment.PaymentAmount)} · ${payment.PaidAt ? new Date(payment.PaidAt).toLocaleDateString("tr-TR") : "Tarih belirtilmemiş"} · Kaydedildi`);
  }

  let currentOpenApproved = [];
  async function refresh() {
    if (message) message.textContent = "Finans kayıtları yükleniyor…";
    try {
      const requests = [api("/expenses")];
      if (isFinance) requests.push(api("/budgets"), api("/payments"));
      const result = await Promise.all(requests);
      const expenses = Array.isArray(result[0].expenses) ? result[0].expenses : [];

      if (expenseList) {
        expenseList.replaceChildren(...expenses.map(renderExpense));
        if (!expenses.length) expenseList.append(item("Gider talebi bulunamadı."));
      }

      if (isFinance && budgetList) {
        const budgets = Array.isArray(result[1].budgets) ? result[1].budgets : [];
        budgetList.replaceChildren(...budgets.map(renderBudget));
        if (!budgets.length) budgetList.append(item("Henüz bütçe kaydı bulunmuyor."));
      }

      if (isFinance && paymentSelect && paymentList) {
        currentOpenApproved = expenses.filter((expense) =>
          expense.Status === "Approved" && asNumber(expense.Amount) - asNumber(expense.PaidTotal) > 0.005
        );
        paymentSelect.replaceChildren(new Option("Gider talebi seçin", ""));
        for (const expense of currentOpenApproved) {
          const remaining = asNumber(expense.Amount) - asNumber(expense.PaidTotal);
          paymentSelect.add(new Option(
            `Gider #${expense.ExpenseRequestID} · ${expense.EventTitle} · kalan ${money(remaining)}`,
            expense.ExpenseRequestID
          ));
        }
        if (!currentOpenApproved.length) paymentSelect.replaceChildren(new Option("Ödeme bekleyen onaylı talep yok", ""));
        const payments = Array.isArray(result[2].payments) ? result[2].payments : [];
        paymentList.replaceChildren(...payments.map(renderPayment));
        if (!payments.length) paymentList.append(item("Ödeme kaydı bulunamadı."));
        updatePaymentRemaining();
      }
      loadErrors.delete("records");
      renderLoadErrors();
    } catch (error) {
      loadErrors.set("records", `Finans kayıtları yüklenemedi: ${error.message}`);
      renderLoadErrors();
    }
  }

  function updatePaymentRemaining() {
    if (!paymentSelect || !paymentAmount || !paymentRemaining) return;
    const selected = currentOpenApproved.find((x) => String(x.ExpenseRequestID) === paymentSelect.value);
    if (!selected) {
      paymentRemaining.textContent = "Ödeme kaydı için bir gider talebi seçin.";
      paymentAmount.removeAttribute("max");
      return;
    }
    const remaining = Math.max(0, asNumber(selected.Amount) - asNumber(selected.PaidTotal));
    paymentRemaining.textContent = `Kalan ödenmemiş tutar: ${money(remaining)}`;
    paymentAmount.max = remaining.toFixed(2);
  }

  if (paymentSelect) paymentSelect.addEventListener("change", updatePaymentRemaining);

  if (budgetForm) {
    budgetForm.addEventListener("submit", async (event) => {
      event.preventDefault();
      const button = budgetForm.querySelector('button[type="submit"]');
      button.disabled = true;
      try {
        const body = formData(budgetForm);
        body.clubId = Number(body.clubId);
        await api("/budgets", { method: "POST", body: JSON.stringify(body) });
        message.textContent = "Kulüp bütçesi kaydedildi.";
        budgetForm.reset();
        await refresh();
      } catch (error) {
        message.textContent = error.message;
      } finally {
        button.disabled = false;
      }
    });
  }

  if (expenseForm) {
    expenseForm.addEventListener("submit", async (event) => {
      event.preventDefault();
      const button = expenseForm.querySelector('button[type="submit"]');
      button.disabled = true;
      try {
        const body = formData(expenseForm);
        body.eventId = Number(body.eventId);
        await api("/expenses", { method: "POST", body: JSON.stringify(body) });
        message.textContent = "Gider talebi oluşturuldu.";
        expenseForm.reset();
        await loadRepresentativeEvents();
        await refresh();
      } catch (error) {
        message.textContent = error.message;
      } finally {
        button.disabled = false;
      }
    });
  }

  if (expenseList) {
    expenseList.addEventListener("click", async (event) => {
      const button = event.target.closest("button[data-decision]");
      if (!button) return;
      button.disabled = true;
      const action = button.dataset.decision;
      try {
        await api(`/expenses/${button.dataset.expenseId}/${action}`, { method: "POST", body: JSON.stringify({}) });
        message.textContent = action === "approve" ? "Gider talebi onaylandı." : action === "reject" ? "Gider talebi reddedildi." : "Taslak incelemeye gönderildi.";
        await refresh();
      } catch (error) {
        message.textContent = error.message;
        button.disabled = false;
      }
    });
  }

  if (paymentForm) {
    if (paymentDate && !paymentDate.value) paymentDate.value = localDate();
    paymentForm.addEventListener("submit", async (event) => {
      event.preventDefault();
      const button = paymentForm.querySelector('button[type="submit"]');
      button.disabled = true;
      try {
        const body = formData(paymentForm);
        body.idempotencyKey = paymentForm.dataset.idempotencyKey || crypto.randomUUID();
        paymentForm.dataset.idempotencyKey = body.idempotencyKey;
        if (body.paidAt) body.paidAt = `${body.paidAt}T12:00:00`;
        await api("/payments", { method: "POST", body: JSON.stringify(body) });
        message.textContent = "Ödeme kaydı oluşturuldu.";
        paymentForm.reset();
        if (paymentDate) paymentDate.value = localDate();
        delete paymentForm.dataset.idempotencyKey;
        await refresh();
      } catch (error) {
        message.textContent = error.message;
      } finally {
        button.disabled = false;
      }
    });
  }

  loadBudgetClubs();
  loadRepresentativeEvents();
  refresh();
})();
