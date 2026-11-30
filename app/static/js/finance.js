(() => {
  const message = document.querySelector("#finance-message");
  const budgetList = document.querySelector("#budget-list");
  const expenseList = document.querySelector("#expense-list");
  const paymentList = document.querySelector("#payment-list");
  const paymentSelect = document.querySelector("#payment-expense");

  const formData = (form) => Object.fromEntries(new FormData(form).entries());
  async function api(path, options = {}) {
    const response = await fetch(`/api/finance${path}`, {
      ...options,
      headers: { Accept: "application/json", ...(options.body ? { "Content-Type": "application/json" } : {}), ...(options.method ? { "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content } : {}), ...options.headers },
    });
    const data = await response.json();
    if (!response.ok) throw new Error(data.error || "Finans işlemi başarısız.");
    return data;
  }
  function item(text) {
    const li = document.createElement("li");
    li.textContent = text;
    return li;
  }
  async function refresh() {
    message.textContent = "Finans kayıtları yükleniyor…";
    try {
      const [budgets, expenses, payments] = await Promise.all([
        api("/budgets"), api("/expenses"), api("/payments"),
      ]);
      budgetList.replaceChildren(...budgets.budgets.map((budget) => item(
        `${budget.ClubName} · ${budget.AcademicYear}: ${budget.BudgetAmount} TL · kullanılabilir ${budget.AvailableBudget} TL`,
      )));
      if (!budgets.budgets.length) budgetList.append(item("Bütçe kaydı bulunamadı."));

      expenseList.replaceChildren(...expenses.expenses.map((expense) => {
        const li = document.createElement("li");
        li.append(document.createTextNode(
          `#${expense.ExpenseRequestID} · ${expense.EventTitle} · ${expense.ExpenseType} · ${expense.Amount} TL · ${expense.Status} · ödenen ${expense.PaidTotal} TL `,
        ));
        if (expense.Status === "Draft") {
          const button = document.createElement("button");
          button.type = "button";
          button.dataset.expenseId = expense.ExpenseRequestID;
          button.dataset.decision = "submit";
          button.textContent = "İncelemeye gönder";
          li.append(button);
        } else if (expense.Status === "Pending") {
          for (const decision of ["approve", "reject"]) {
            const button = document.createElement("button");
            button.type = "button";
            button.dataset.expenseId = expense.ExpenseRequestID;
            button.dataset.decision = decision;
            button.textContent = decision === "approve" ? "Onayla" : "Reddet";
            li.append(button);
          }
        }
        return li;
      }));
      if (!expenses.expenses.length) expenseList.append(item("Gider talebi bulunamadı."));

      const approved = expenses.expenses.filter((expense) => expense.Status === "Approved");
      paymentSelect.replaceChildren(new Option("Gider talebi seçin", ""), ...approved.map((expense) =>
        new Option(`#${expense.ExpenseRequestID} · ${expense.EventTitle} · ${expense.Amount} TL`, expense.ExpenseRequestID),
      ));
      paymentList.replaceChildren(...payments.payments.map((payment) => item(
        `#${payment.PaymentID} · gider #${payment.ExpenseRequestID} · ${payment.PaymentAmount} TL · ${payment.PaidAt}`,
      )));
      if (!payments.payments.length) paymentList.append(item("Ödeme kaydı bulunamadı."));
      message.textContent = "";
    } catch (error) {
      message.textContent = error.message;
    }
  }

  document.querySelector("#budget-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    try {
      await api("/budgets", { method: "POST", body: JSON.stringify(formData(form)) });
      message.textContent = "Bütçe kaydedildi.";
      form.reset();
      await refresh();
    } catch (error) { message.textContent = error.message; }
  });

  document.querySelector("#expense-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    try {
      await api("/expenses", { method: "POST", body: JSON.stringify(formData(form)) });
      message.textContent = "Gider talebi oluşturuldu.";
      form.reset();
      await refresh();
    } catch (error) { message.textContent = error.message; }
  });

  expenseList.addEventListener("click", async (event) => {
    const button = event.target.closest("button[data-decision]");
    if (!button) return;
    button.disabled = true;
    try {
      const action = button.dataset.decision;
      await api(`/expenses/${button.dataset.expenseId}/${action}`, { method: "POST", body: JSON.stringify({}) });
      message.textContent = action === "approve" ? "Gider onaylandı." : action === "reject" ? "Gider reddedildi." : "Taslak incelemeye gönderildi.";
      await refresh();
    } catch (error) { message.textContent = error.message; button.disabled = false; }
  });

  document.querySelector("#payment-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const button = form.querySelector("button[type=submit]");
    button.disabled = true;
    try {
      const body = formData(form);
      body.idempotencyKey = form.dataset.idempotencyKey || crypto.randomUUID();
      form.dataset.idempotencyKey = body.idempotencyKey;
      await api("/payments", { method: "POST", body: JSON.stringify(body) });
      message.textContent = "Ödeme kaydedildi.";
      form.reset();
      delete form.dataset.idempotencyKey;
      await refresh();
    } catch (error) { message.textContent = error.message; }
    finally { button.disabled = false; }
  });

  refresh();
})();
