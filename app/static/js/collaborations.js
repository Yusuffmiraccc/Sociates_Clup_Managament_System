(() => {
  const root = "/api/collaborations";
  const csrf = document.querySelector('meta[name="csrf-token"]').content;
  const message = document.getElementById("collaboration-message");
  const $ = (id) => document.getElementById(id);
  let activeClubs = [];
  let selectedId = null;

  async function api(path, options = {}) {
    const response = await fetch(`${root}${path}`, {
      credentials: "same-origin",
      ...options,
      headers: { "Content-Type": "application/json", "X-CSRF-Token": csrf, ...(options.headers || {}) },
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(data.error || `İstek başarısız (${response.status}).`);
    return data;
  }

  function option(select, value, label) {
    const item = document.createElement("option");
    item.value = value;
    item.textContent = label;
    select.append(item);
  }

  async function loadClubs() {
    const data = await api("/clubs");
    activeClubs = data.clubs;
    const selector = document.querySelector('#collaboration-form [name="createdByClubId"]');
    selector.replaceChildren();
    option(selector, "", "Kulüp seçin");
    activeClubs.forEach((club) => option(selector, club.ClubID, club.ClubName));
  }

  async function loadInvitations() {
    const { invitations } = await api("/invitations");
    const list = $("invitation-list");
    list.replaceChildren();
    invitations.forEach((invitation) => {
      const item = document.createElement("li");
      item.append(document.createTextNode(`${invitation.Title} — ${invitation.Responsibility || "Sorumluluk belirtilmedi"} `));
      ["Accepted", "Rejected"].forEach((decision) => {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = decision === "Accepted" ? "Kabul et" : "Reddet";
        button.addEventListener("click", async () => {
          try {
            await api(`/${invitation.CollaborationID}/invitations/${invitation.ClubID}/respond`, { method: "POST", body: JSON.stringify({ decision }) });
            message.textContent = "Davet yanıtınız kaydedildi.";
            await refresh();
          } catch (error) { message.textContent = error.message; }
        });
        item.append(button);
      });
      list.append(item);
    });
  }

  async function loadList() {
    const { collaborations } = await api("");
    const list = $("collaboration-list");
    list.replaceChildren();
    collaborations.forEach((collaboration) => {
      const item = document.createElement("li");
      const button = document.createElement("button");
      button.type = "button";
      button.textContent = `${collaboration.Title} (${collaboration.Status})`;
      button.addEventListener("click", () => showDetail(collaboration.CollaborationID));
      item.append(button);
      list.append(item);
    });
    if (selectedId && collaborations.some((item) => item.CollaborationID === selectedId)) await showDetail(selectedId);
  }

  async function showDetail(id) {
    const { collaboration, clubs, tasks } = await api(`/${id}`);
    selectedId = id;
    $("detail-panel").hidden = false;
    $("detail-title").textContent = `${collaboration.Title} — ${collaboration.Status}`;
    const controlsLocked = collaboration.Status !== "Open";
    $("invite-form").querySelector("button").disabled = controlsLocked;
    $("task-form").querySelector("button").disabled = controlsLocked;
    let closeActions = $("detail-title").parentElement.querySelector(".close-actions");
    if (!closeActions) {
      closeActions = document.createElement("span");
      closeActions.className = "close-actions";
      $("detail-title").after(closeActions);
    }
    closeActions.replaceChildren();
    if (collaboration.Status === "Open") ["Completed", "Cancelled"].forEach((status) => {
      const button = document.createElement("button");
      button.type = "button";
      button.textContent = status === "Completed" ? "İş birliğini tamamla" : "İş birliğini iptal et";
      button.addEventListener("click", async () => {
        try {
          await api(`/${id}/status`, { method: "PATCH", body: JSON.stringify({ status }) });
          message.textContent = "İş birliğinin durumu güncellendi.";
          await refresh();
        } catch (error) { message.textContent = error.message; }
      });
      closeActions.append(button);
    });
    const clubList = $("club-list");
    clubList.replaceChildren();
    clubs.forEach((club) => {
      const item = document.createElement("li");
      item.textContent = `${club.ClubName}: ${club.InvitationStatus}${club.Responsibility ? ` — ${club.Responsibility}` : ""}`;
      clubList.append(item);
    });
    const invited = new Set(clubs.map((club) => club.ClubID));
    const inviteSelector = document.querySelector('#invite-form [name="clubId"]');
    inviteSelector.replaceChildren();
    option(inviteSelector, "", "Kulüp seçin");
    activeClubs.filter((club) => !invited.has(club.ClubID)).forEach((club) => option(inviteSelector, club.ClubID, club.ClubName));
    const accepted = clubs.filter((club) => club.InvitationStatus === "Accepted");
    const taskSelector = document.querySelector('#task-form [name="assignedClubId"]');
    taskSelector.replaceChildren();
    option(taskSelector, "", "Kulüp seçin");
    accepted.forEach((club) => option(taskSelector, club.ClubID, club.ClubName));
    $("invite-form").elements.collaborationId.value = id;
    $("task-form").elements.collaborationId.value = id;
    const taskList = $("task-list");
    taskList.replaceChildren();
    tasks.forEach((task) => {
      const item = document.createElement("li");
      item.append(document.createTextNode(`${task.Title} — ${task.AssignedClubName} — ${task.Status}${task.DueDate ? ` — ${task.DueDate}` : ""} `));
      if (task.Status !== "Completed") {
        const next = task.Status === "Open" ? ["InProgress", "Blocked"] : task.Status === "Blocked" ? ["InProgress", "Completed"] : ["Blocked", "Completed"];
        next.forEach((status) => {
          const button = document.createElement("button");
          button.type = "button";
          button.textContent = status;
          button.addEventListener("click", async () => {
            try {
              await api(`/tasks/${task.CollaborationTaskID}`, { method: "PATCH", body: JSON.stringify({ status }) });
              await showDetail(id);
              message.textContent = "Görev durumu güncellendi.";
            } catch (error) { message.textContent = error.message; }
          });
          item.append(button);
        });
      }
      taskList.append(item);
    });
  }

  async function refresh() {
    message.textContent = "";
    await loadClubs();
    await Promise.all([loadInvitations(), loadList()]);
  }

  $("collaboration-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const formElement = event.currentTarget;
    const form = new FormData(formElement);
    try {
      const data = await api("", { method: "POST", body: JSON.stringify({ createdByClubId: form.get("createdByClubId"), title: form.get("title"), description: form.get("description") || null, relatedEventId: form.get("relatedEventId") || null }) });
      formElement.reset();
      message.textContent = "İş birliği oluşturuldu.";
      await refresh();
      await showDetail(data.collaboration.CollaborationID);
    } catch (error) { message.textContent = error.message; }
  });

  $("invite-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const id = form.get("collaborationId");
    try {
      await api(`/${id}/invites`, { method: "POST", body: JSON.stringify({ clubId: form.get("clubId"), responsibility: form.get("responsibility") || null }) });
      message.textContent = "Kulüp davet edildi.";
      await showDetail(id);
    } catch (error) { message.textContent = error.message; }
  });

  $("task-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const formElement = event.currentTarget;
    const form = new FormData(formElement);
    const id = form.get("collaborationId");
    try {
      await api(`/${id}/tasks`, { method: "POST", body: JSON.stringify({ assignedClubId: form.get("assignedClubId"), title: form.get("title"), description: form.get("description") || null, dueDate: form.get("dueDate") || null }) });
      formElement.reset();
      await showDetail(id);
      message.textContent = "Görev oluşturuldu.";
    } catch (error) { message.textContent = error.message; }
  });

  refresh().catch((error) => { message.textContent = error.message; });
})();
