(() => {
  const selector = "main[data-edit-in-place]";
  const controls = form => Array.from(form.elements).filter(control => control.matches("button, input[type='submit']"));

  function replaceMain(html, focus, saved) {
    const main = document.querySelector(selector);
    const replacement = html.querySelector(selector);
    if (!main || !replacement) return false;

    main.replaceWith(replacement);
    document.title = html.title || document.title;
    const forms = Array.from(replacement.querySelectorAll("form"));
    const control = forms[focus.form] && controls(forms[focus.form])[focus.control];
    control?.focus({ preventScroll: true });
    document.dispatchEvent(new CustomEvent("posebook:replaced", { detail: { saved } }));
    return true;
  }

  function showFlashes(html) {
    const flashes = html.querySelector("[data-flash-messages]");
    if (flashes) document.querySelector("[data-flash-messages]")?.replaceChildren(...flashes.children);
  }

  // A response that is not the edit page comes from a proxy or a failed server, so say which.
  function showFailure(response) {
    const alert = document.createElement("p");
    alert.className = "flash flash-alert";
    alert.setAttribute("role", "alert");
    alert.textContent = !response ? "Your changes could not be saved. Check your connection and try again."
      : response.status === 413 ? "Your changes could not be saved. The upload is too large."
        : "Your changes could not be saved. Try again later.";
    document.querySelector("[data-flash-messages]")?.replaceChildren(alert);
  }

  async function load(url, init) {
    const response = await fetch(url, { ...init, headers: { Accept: "text/html" } });
    return { response, html: new DOMParser().parseFromString(await response.text(), "text/html") };
  }

  document.addEventListener("submit", async event => {
    const form = event.target.closest?.(`${selector} form:not([data-navigate])`);
    const method = (event.submitter?.formMethod || form?.method || "").toLowerCase();
    const target = event.submitter?.formTarget || form?.target;
    if (!form || event.defaultPrevented || event.submitter?.hasAttribute("data-navigate") ||
        method !== "post" || (target && target !== "_self")) return;

    event.preventDefault();
    const main = form.closest(selector);
    const forms = Array.from(main.querySelectorAll("form"));
    const buttons = controls(form);
    const focus = { form: forms.indexOf(form), control: Math.max(buttons.indexOf(event.submitter), 0) };
    const body = new FormData(form, event.submitter);
    const disabled = buttons.map(button => button.disabled);
    buttons.forEach(button => {
      button.disabled = true;
      button.setAttribute("aria-busy", "true");
    });

    let submitted;
    try {
      submitted = await load(event.submitter?.hasAttribute("formaction") ? event.submitter.formAction : form.action, { method: "POST", body });
      if (!submitted.response.redirected) {
        if (!replaceMain(submitted.html, focus, false)) throw new Error("Edit page not found");
        showFlashes(submitted.html);
        return;
      }
    } catch {
      // Keep what the person typed instead of reloading it away.
      buttons.forEach((button, index) => {
        button.disabled = disabled[index];
        button.removeAttribute("aria-busy");
      });
      showFailure(submitted?.response);
      document.dispatchEvent(new CustomEvent("posebook:failed"));
      return;
    }

    try {
      const current = await load(location.href);
      if (new URL(current.response.url).pathname !== location.pathname || !replaceMain(current.html, focus, true)) {
        location.assign(current.response.url);
        return;
      }
      showFlashes(submitted.html);
    } catch {
      location.assign(location.href);
    }
  });
})();
