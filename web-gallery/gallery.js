(function () {
  const app = document.getElementById("app");

  function sessionIdFromPath() {
    const parts = window.location.pathname.split("/").filter(Boolean);
    if (parts[0] === "s" && parts[1]) return parts[1];
    return parts[parts.length - 1] || "";
  }

  function renderError(message) {
    app.innerHTML = `<h1>Gallery</h1><p class="error">${message}</p>`;
  }

  function escapeAttr(value) {
    return String(value)
      .replace(/&/g, "&amp;")
      .replace(/"/g, "&quot;")
      .replace(/</g, "&lt;");
  }

  function heroMarkup(round) {
    if (!round) {
      return `<p class="muted">No photos yet.</p>`;
    }
    if (round.animationURL && round.animationKind === "mp4") {
      return `<video src="${escapeAttr(round.animationURL)}" poster="${escapeAttr(round.compositeURL)}" controls loop muted playsinline></video>`;
    }
    if (round.animationURL && round.animationKind === "gif") {
      return `<img src="${escapeAttr(round.animationURL)}" alt="${escapeAttr(round.label)}" />`;
    }
  return `<img src="${escapeAttr(round.compositeURL)}" alt="${escapeAttr(round.label)}" />`;
  }

  function roundCard(round) {
    const media =
      round.animationURL && round.animationKind === "mp4"
        ? `<video src="${escapeAttr(round.animationURL)}" poster="${escapeAttr(round.compositeURL)}" loop muted playsinline></video>`
        : round.animationURL
          ? `<img src="${escapeAttr(round.animationURL)}" alt="${escapeAttr(round.label)}" />`
          : `<img src="${escapeAttr(round.compositeURL)}" alt="${escapeAttr(round.label)}" />`;

    const downloadHref = round.animationURL || round.compositeURL;
    const slots =
      round.slots && round.slots.length
        ? `<div class="slot-row">${round.slots
            .map(
              (s) =>
                `<a href="${escapeAttr(s.url)}" download><img src="${escapeAttr(s.url)}" alt="${escapeAttr(s.slotId)}" /></a>`
            )
            .join("")}</div>`
        : "";

    return `
      <article class="round-card">
        <h2>${escapeAttr(round.label)}</h2>
        <a href="${escapeAttr(downloadHref)}" download>${media}</a>
        ${slots}
      </article>
    `;
  }

  async function load() {
    const sessionId = sessionIdFromPath();
    if (!sessionId) {
      app.innerHTML =
        '<h1>VIVITOK Gallery</h1><p class="muted">Open a share link like <code>/s/&lt;session-id&gt;</code>.</p>';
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

    const rounds = (manifest.rounds && manifest.rounds.length > 0)
      ? manifest.rounds
      : manifest.compositeURL
        ? [
            {
              roundId: manifest.sessionId,
              label: "Your photos",
              compositeURL: manifest.compositeURL,
              slots: manifest.slots || [],
              animationURL: null,
              animationKind: null,
            },
          ]
        : [];

    const heroRound = rounds[rounds.length - 1] || null;

    app.innerHTML = `
      <header class="header">
        <h1>Your photos</h1>
        <p class="muted">Session ${manifest.sessionId || sessionId}</p>
      </header>
      <section class="hero">
        ${heroMarkup(heroRound)}
      </section>
      <section class="rounds">
        ${rounds.map(roundCard).join("")}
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