(function () {
  const app = document.getElementById("app");

  function sessionIdFromPath() {
    const parts = window.location.pathname.split("/").filter(Boolean);
    // Supports /s/{sessionId} or /{sessionId}
    if (parts[0] === "s" && parts[1]) return parts[1];
    return parts[parts.length - 1] || "";
  }

  function renderError(message) {
    app.innerHTML = `<h1>Gallery</h1><p class="error">${message}</p>`;
  }

  async function load() {
    const sessionId = sessionIdFromPath();
    if (!sessionId) {
      app.innerHTML =
        "<h1>VIVITOK Gallery</h1><p class=\"muted\">Open a share link like <code>/s/&lt;session-id&gt;</code>.</p>";
      return;
    }

    const manifestURL =
      (window.VIVITOK_GALLERY && window.VIVITOK_GALLERY.manifestURL(sessionId)) ||
      `/sessions/${sessionId}/manifest.json`;

    let manifest;
    try {
      const res = await fetch(manifestURL, { cache: "no-store" });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      manifest = await res.json();
    } catch (err) {
      renderError(
        `Could not load photos for session ${sessionId}. (${err.message || err})`
      );
      return;
    }

    const slots = manifest.slots || [];
    app.innerHTML = `
      <header class="header">
        <h1>Your photos</h1>
        <p class="muted">Session ${manifest.sessionId || sessionId}</p>
      </header>
      <section class="hero">
        <img src="${manifest.compositeURL}" alt="Composite print" />
      </section>
      <section class="grid">
        ${slots
          .map(
            (s) =>
              `<a href="${s.url}" download><img src="${s.url}" alt="${s.slotId}" /></a>`
          )
          .join("")}
      </section>
      <footer class="footer">
        <button type="button" class="primary" disabled title="Zip bundling is a post-v1 enhancement">
          Download All (coming soon)
        </button>
      </footer>
    `;
  }

  load();
})();