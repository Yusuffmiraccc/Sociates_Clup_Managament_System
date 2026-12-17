(() => {
  const input = document.getElementById("page-search");
  if (!input) return;
  input.addEventListener("input", () => {
    const query = input.value.trim().toLocaleLowerCase("tr-TR");
    document.querySelectorAll("main tr, main li").forEach((row) => {
      row.hidden = Boolean(query) && !row.textContent.toLocaleLowerCase("tr-TR").includes(query);
    });
  });
})();
