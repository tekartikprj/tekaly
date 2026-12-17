// The splash of a Flutter web app in its own image, shown while the app
// loads: its logo, its name and a spinner, in its colors, light or dark as
// the device. Hidden by tekartik_web_splash (`webSplashHide()`), like
// tekaly_splash.js (the tekartik logo), whose element it shares:
// `<div id="app_splash" class="app-loading">`.
//
// Configured by the attributes of its own script tag, all optional:
//
//   <script src="assets/packages/tekaly_assets/js/tekaly_app_splash.js"
//     data-logo="icons/Icon-192.png" data-name="My App"
//     data-background="#FAF6F2" data-color="#1A1C20" data-accent="#1C5FB8"
//     data-dark-background="#111318" data-dark-color="#E2E2E9"
//     data-dark-accent="#ABC7FF"
//     data-font="assets/packages/festenao_theme/fonts/poppins/Poppins-Bold.ttf"></script>
//
// - data-logo: the logo, shown 96 css pixels wide (a 192 pixels image);
// - data-name: the name under it;
// - data-background, data-color (the name), data-accent (the spinner): the
//   light colors; data-dark-*: the dark ones, the light ones by default;
// - data-spinner-delay: the milliseconds before the spinner fades in,
//   1000 by default (a quick load shows no spinner at all), 0 for at once;
// - data-font: the font file of the name (shown at weight 800), the one
//   the app draws its own splash with (festenao: Poppins-Bold.ttf, the
//   boldest Poppins of loadFestenaoFonts), so that the name does not
//   change font when the app takes over; the system font by default. The name waits for it (font-display: block, 3 s at most),
//   the logo does not; the app then reads the file from the cache.
//
// The logo stays in the middle of the screen, the name and the spinner
// under it (16 px, the name, 24 px, a 36 px spinner): festenao's
// FestenaoSplashScreen(centerLogo: true) and the Android launch screen put
// it there too, so that the splash of the Flutter app follows it unseen.
(function () {
  const script = document.currentScript;
  const data = (script && script.dataset) || {};
  const style = document.createElement("style");
  style.textContent = `
#app_splash {
    position: fixed;
    inset: 0;
    z-index: 100;
    /* As much room above the logo as under it: the logo in the middle. */
    display: grid;
    grid-template-rows: 1fr auto 1fr;
    justify-items: center;
    padding: 0 32px;
    box-sizing: border-box;
    background: var(--app-splash-background, #FFFFFF);
    color: var(--app-splash-color, #1A1C20);
    font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
    opacity: 0;
    transition: opacity 300ms cubic-bezier(0, 0, 0.2, 1);
    will-change: opacity;
}

#app_splash.app-loading {
    opacity: 1;
}

#app_splash .app-splash-logo {
    grid-row: 2;
    width: 96px;
    height: 96px;
    object-fit: contain;
}

#app_splash .app-splash-below {
    grid-row: 3;
    align-self: start;
    display: flex;
    flex-direction: column;
    align-items: center;
}

#app_splash .app-splash-name {
    margin-top: 16px;
    font-size: 24px;
    line-height: 32px;
    font-weight: 800;
    text-align: center;
}

#app_splash .app-splash-spinner {
    margin-top: 24px;
    width: 36px;
    height: 36px;
    box-sizing: border-box;
    border: 4px solid transparent;
    border-top-color: var(--app-splash-accent, currentColor);
    border-right-color: var(--app-splash-accent, currentColor);
    border-radius: 50%;
    /* Turns from the start, seen once faded in after its delay. */
    animation: app-splash-spin 1s linear infinite,
        app-splash-appear 400ms cubic-bezier(0, 0, 0.2, 1)
        var(--app-splash-spinner-delay, 1000ms) both;
}

@keyframes app-splash-spin {
    to {
        transform: rotate(360deg);
    }
}

@keyframes app-splash-appear {
    from {
        opacity: 0;
    }
}

@media (prefers-color-scheme: dark) {
    #app_splash {
        background: var(--app-splash-dark-background, var(--app-splash-background, #121212));
        color: var(--app-splash-dark-color, var(--app-splash-color, #E2E2E9));
    }

    #app_splash .app-splash-spinner {
        border-top-color: var(--app-splash-dark-accent, var(--app-splash-accent, currentColor));
        border-right-color: var(--app-splash-dark-accent, var(--app-splash-accent, currentColor));
    }
}

@media (prefers-reduced-motion: reduce) {
    #app_splash .app-splash-spinner {
        /* Slower turns, the same fade in. */
        animation-duration: 3s, 400ms;
    }
}
`;
  if (data.font) {
    // The name in the font of the app.
    style.textContent += `
@font-face {
    font-family: "app-splash-font";
    src: url(${JSON.stringify(data.font)});
    font-weight: 800;
    font-display: block;
}

#app_splash .app-splash-name {
    font-family: "app-splash-font", system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
}
`;
  }
  document.head.appendChild(style);

  const div = document.createElement("div");
  div.id = "app_splash";
  div.className = "app-loading";
  div.setAttribute("role", "progressbar");
  if (data.name) {
    div.setAttribute("aria-label", data.name);
  }
  const colors = {
    background: data.background,
    color: data.color,
    accent: data.accent,
    "dark-background": data.darkBackground,
    "dark-color": data.darkColor,
    "dark-accent": data.darkAccent,
  };
  for (const [name, value] of Object.entries(colors)) {
    if (value) {
      div.style.setProperty(`--app-splash-${name}`, value);
    }
  }
  if (data.logo) {
    const logo = document.createElement("img");
    logo.className = "app-splash-logo";
    logo.src = data.logo;
    logo.alt = "";
    // A missing logo leaves the name and the spinner.
    logo.onerror = () => logo.remove();
    div.appendChild(logo);
  }
  // The delay of the spinner, in milliseconds (data-spinner-delay).
  const spinnerDelay = Number(data.spinnerDelay);
  if (data.spinnerDelay && Number.isFinite(spinnerDelay) && spinnerDelay >= 0) {
    div.style.setProperty("--app-splash-spinner-delay", `${spinnerDelay}ms`);
  }
  const below = document.createElement("div");
  below.className = "app-splash-below";
  if (data.name) {
    const name = document.createElement("div");
    name.className = "app-splash-name";
    name.textContent = data.name;
    below.appendChild(name);
  }
  const spinner = document.createElement("div");
  spinner.className = "app-splash-spinner";
  below.appendChild(spinner);
  div.appendChild(below);
  document.body.appendChild(div);
})();
