(function () {
  "use strict";
  let preview, columns, flags = [], target, pending = false;
  const tip = document.createElement("div");
  tip.id = "dq-tooltip";
  tip.setAttribute("role", "tooltip");
  tip.hidden = true;

  function hideTip() {
    tip.hidden = true;
    tip.textContent = "";
  }

  function showTip(button, flag) {
    const evidence = flag.evidence.split("\n");
    const reasons = flag.reason.split("\n");
    const sections = flag.method.split("\n").map((name, i) =>
      [name, evidence[i], reasons[i]].join("\n"));
    const heading = flag.column === 0 ? "Exact duplicate row · Original row " + flag.row :
      "Variable: " + flag.name + "\nObserved value: " + flag.value;
    tip.textContent = heading + "\n\n" + sections.join("\n\n") + "\n\nVerify against the source if appropriate.";
    tip.hidden = false;
    const rect = button.getBoundingClientRect();
    tip.style.left = Math.max(8, Math.min(rect.left, innerWidth - tip.offsetWidth - 8)) + "px";
    const top = rect.bottom + tip.offsetHeight < innerHeight - 8 ?
      rect.bottom + 3 : Math.max(8, rect.top - tip.offsetHeight - 3);
    tip.style.top = top + "px";
  }

  function warning(flag) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "dq-warning";
    button.setAttribute("aria-label", "Review " + flag.name + ", original row " + flag.row);
    button.setAttribute("aria-describedby", tip.id);
    if (flag.column === 0) {
      button.classList.add("dq-copy");
      button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" width="16" height="16" ' +
        'fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round">' +
        '<rect x="8" y="8" width="13" height="14" rx="2"/><path d="M5 16H3V2h13v3"/></svg>';
    } else {
      button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" width="15" height="15">' +
        '<path fill="currentColor" d="M10.3 3a2 2 0 0 1 3.4 0l9.1 16a2 2 0 0 1-1.7 3H2.9a2 2 0 0 1-1.7-3Z"/>' +
        '<path stroke="white" stroke-width="2.3" stroke-linecap="round" d="M12 9v5m0 4v.1"/></svg>';
    }
    button.onmouseenter = button.onfocus = () => showTip(button, flag);
    button.onmouseleave = button.onblur = hideTip;
    button.onkeydown = event => { if (event.key === "Escape") hideTip(); };
    return button;
  }

  // DT's server-side response carries the original one-based indices, even
  // after a sort or search. Never treat the display position as a file row.
  function paint() {
    hideTip();
    if (!preview || !preview.ajax.json()) return;
    const json = preview.ajax.json();
    const body = preview.table().body();
    body.querySelectorAll(".dq-warning").forEach(el => el.remove());
    body.querySelectorAll(".dq-duplicate").forEach(el => el.classList.remove("dq-duplicate"));
    body.querySelectorAll(".dq-target").forEach(el => el.classList.remove("dq-target"));
    const rows = $.makeArray(json.DT_rows_current);
    // Column zero denotes a whole-row finding, even if some columns are hidden.
    function previewNode(item) {
      const row = rows.indexOf(item.row), col = columns.indexOf(item.column);
      if (row >= 0 && item.column === 0) return preview.row(row).node();
      if (row >= 0 && col >= 0) return preview.cell(row, col).node();
    }
    for (const flag of flags) {
      const node = previewNode(flag);
      if (!node) continue;
      if (flag.column === 0) {
        node.classList.add("dq-duplicate");
        node.cells[0].prepend(warning(flag));
      } else node.appendChild(warning(flag));
    }
    if (!target || (target.column !== 0 && !columns.includes(target.column))) return;
    const node = previewNode(target);
    if (node) {
      node.classList.add("dq-target");
      if (pending) {
        pending = false;
        requestAnimationFrame(() => node.scrollIntoView({ block: "center", inline: "center" }));
      }
    } else if (pending) {
      const index = $.makeArray(json.DT_rows_all).indexOf(target.row);
      if (index >= 0) {
        const page = Math.floor(index / preview.page.len());
        if (preview.page() !== page) preview.page(page).draw("page");
      } else if (!target.resetRequested && json.recordsFiltered < json.recordsTotal) {
        target.resetRequested = true;
        // Clear DataTables' search state before DT redraws its filter widgets.
        // An input event alone can be debounced past that redraw.
        preview.search("").columns().search("");
        preview.shinyMethods.updateSearch({ global: "", columns: "" });
      }
    }
  }

  window.bindQueryPreview = function (table, ids) {
    preview = table;
    columns = ids;
    table.on("draw.dt", paint);
  };

  $(function () {
    document.body.appendChild(tip);
    document.addEventListener("scroll", event => { if (event.target !== tip) hideTip(); }, true);
    Shiny.addCustomMessageHandler("dqFlags", items => { flags = items; paint(); });
    Shiny.addCustomMessageHandler("dqJump", item => { target = item; pending = true; paint(); });
    Shiny.addCustomMessageHandler("dqClear", newDataset => {
      if (newDataset) flags = [];
      target = null;
      pending = false;
      paint();
    });

    $("#dq_plan").on("change", "select.dq-type, .dq-methods input", function () {
      const row = this.closest("tr");
      const type = row.querySelector(".dq-type");
      const controls = row.querySelector(".dq-methods");
      const methods = [];
      for (const box of controls.querySelectorAll("input")) {
        if (box.value === "exclude") continue;
        if (this === type) box.checked = type.selectedOptions[0].dataset.methods.split(" ").includes(box.value);
        if (box.checked) methods.push(box.value);
      }
      Shiny.setInputValue("dq_edit", {
        column: Number(controls.dataset.column), type: type.value, methods,
        exclude: controls.querySelector('[value="exclude"]').checked
      }, { priority: "event" });
    });
  });
})();
