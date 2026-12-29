import { defineLandingPage } from "subzerodev-platform-ui-landing-page";

const repository = "https://github.com/The-Running-Dev/SubZeroDev.WindowManager";

const body = `
<header class="bar">
  <span class="mark"><img src="/mark.svg" width="26" height="26" alt="">WindowManager</span>
  <nav>
    <a href="/docs/quick-start/">Quick start</a>
    <a href="#back">Getting Explorer back</a>
    <a href="#status">Status</a>
    <a href="${repository}">GitHub</a>
  </nav>
</header>
<main>
  <section class="hero">
    <div>
      <p class="eyebrow">Pre-release &middot; no official release &middot; no licence</p>
      <h1>A desktop environment for Windows&nbsp;11</h1>
      <p class="lead">SubZeroDev.WindowManager adds its own panels, launcher, window list and themes to Windows 11. It is written in C#, and features are plugins. It runs beside Explorer by default. It can also take Explorer's place as your shell, which has not yet been checked on a real sign-in.</p>
      <p class="actions"><a class="button" href="/docs/quick-start/">Quick start</a><a href="${repository}">Read the source</a></p>
    </div>
    <figure>
      <div class="processes">
        <div class="process"><strong>Guardian</strong><span>Starts the host, restarts it if it fails, and puts the desktop back.</span></div>
        <div class="link">watches</div>
        <div class="process"><strong>Host</strong><span>Draws the panels and themes, holds Settings, runs the plugins.</span></div>
        <div class="link">runs</div>
        <div class="process"><strong>Plugin workers</strong><span>Clock, launcher, window list and the rest, each in its own process.</span></div>
      </div>
      <figcaption>Illustration of how the processes relate. It is not a screenshot; no screenshots are published yet.</figcaption>
    </figure>
  </section>

  <section id="warning">
    <h2>Read this before you run it</h2>
    <div class="warn">
      <ul>
        <li><strong>Start beside Explorer.</strong> That is the default. Try shell replacement only in a virtual machine you can roll back.</li>
        <li><strong>The ways back to Explorer are not yet proven.</strong> They are tested with stand-ins, but none has been exercised on a real sign-in (<a href="${repository}/issues/28">issue 28</a>). Know the <a href="#by-hand">manual way back</a> first.</li>
        <li><strong>While the app is your shell, do not move, rename or delete its folder.</strong> Windows would have nothing to start at sign-in, and the fallback that starts Explorer lives in that folder. You could be left with no taskbar or desktop. Switch it off first.</li>
        <li><strong>Plugins are not sandboxed.</strong> A plugin you install can do anything your Windows account can, whatever its manifest says it needs.</li>
        <li><strong>Do not run the whole test suite on your own desktop.</strong> Some tests take over the screen and change display modes.</li>
      </ul>
    </div>
  </section>

  <section>
    <h2>Two ways to run it</h2>
    <div class="columns">
      <div>
        <h3>Beside Explorer (default)</h3>
        <p>Your taskbar, Start menu and desktop stay. The app adds a panel along the bottom of the primary monitor with a launcher and a clock. Other items, such as the window list, can be added in Settings. Ctrl+Alt+Space opens the launcher.</p>
      </div>
      <div>
        <h3>As your shell (opt in)</h3>
        <p>Windows starts the app at sign-in and Explorer does not run. The app draws the wallpaper, notification area and Alt+Tab, and takes over the Windows key. The Start menu and Windows taskbar are gone. Desktop icons are a gadget you add in Settings.</p>
      </div>
    </div>
  </section>

  <section>
    <h2>What works today</h2>
    <p class="intro">&ldquo;Built&rdquo; here means the code is on the main branch and covered by automated tests, which use fake devices and stand-in apps. It does not mean it has been used day to day.</p>
    <table>
      <thead><tr><th>Where</th><th>Built</th></tr></thead>
      <tbody>
        <tr><th>Both modes</th><td>Panels and layouts, launcher with app search and run, window list, clock, desktop icons gadget, volume, network and battery indicators, three looks, a Settings window, plugin install from a zip or folder, a plugin SDK and packing tool</td></tr>
        <tr><th>As your shell only</th><td>Notification area, notification pop-ups and centre (needs <a href="/docs/replacement-mode/">manual setup</a>), virtual desktops, quick settings, Win+X menu, Alt+Tab switcher, lock, sleep, sign out, restart and shut down, wallpaper, Windows-key shortcuts</td></tr>
      </tbody>
    </table>
    <h3>Not yet verified, or not there</h3>
    <ul class="edges">
      <li>Shell replacement on a real sign-in, and a week of daily use.</li>
      <li>Notifications without Explorer, live window thumbnails, the real Alt+Tab chord, and real Wi-Fi, Bluetooth and monitor brightness hardware.</li>
      <li>Progress bars and badges from other apps on taskbar buttons are not supported.</li>
      <li>There is no Start menu or calendar flyout in shell mode.</li>
      <li>Despite the name, it does not tile or arrange your windows. Windows still does that.</li>
      <li>Windows 11 22H2 or later on x64 only. Arm64 is not supported.</li>
    </ul>
  </section>

  <section>
    <h2>Build it and try it</h2>
    <p class="intro">There is nothing official to download, so you build it. You need Windows 11 (x64), Git, PowerShell 7 and the .NET 10 SDK (10.0.300 or later).</p>
    <pre><code>git clone ${repository}.git
cd SubZeroDev.WindowManager
pwsh build/release.ps1 -Version 0.1.0
.\\artifacts\\release\\SubZeroDev.WindowManager.exe</code></pre>
    <p>That runs it beside Explorer. To stop, right-click the panel and choose <strong>Exit SubZeroDev.WindowManager</strong>. The <a href="/docs/quick-start/">quick start</a> covers what it saves on your PC and how to remove it.</p>
  </section>

  <section id="back">
    <h2>Getting back to the normal Windows shell</h2>
    <p class="intro">Beside Explorer, exit from the panel menu; Explorer never stopped. If the app is your shell, use one of these. None has yet been checked on a real sign-in.</p>
    <ol class="steps">
      <li><strong>For now:</strong> right-click a panel and choose Exit. The app is meant to start Explorer for the rest of the session. The next sign-in starts the app again.</li>
      <li><strong>For good:</strong> right-click a panel, choose Settings, then Appearance, turn off <strong>Use as my shell</strong>, and sign out and in.</li>
      <li><strong>At sign-in:</strong> hold Shift while you sign in to get Explorer for that session.</li>
      <li><strong>Automatically:</strong> if the host keeps failing (by default, more than three restarts in five minutes), the guardian starts Explorer.</li>
    </ol>
    <h3 id="by-hand">By hand, when nothing else works</h3>
    <ol class="steps">
      <li>Press Ctrl+Alt+Del and open Task Manager.</li>
      <li>Choose <strong>Run new task</strong>, enter <code>cmd</code>, and do not tick the box for administrator rights.</li>
      <li>Remove your account's shell setting, then sign out:</li>
    </ol>
    <pre><code>reg delete "HKCU\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Winlogon" /v Shell /f
shutdown /l</code></pre>
    <p>Sign in again and Explorer is your shell. This suits an account that had no custom shell before. If yours had one, the previous value is recorded in <code>%LOCALAPPDATA%\\SubZeroDev\\WindowManager\\shell.json</code>. Keep a second administrator account on any machine you experiment on.</p>
  </section>

  <section id="status">
    <h2>Status: pre-release</h2>
    <ul class="edges">
      <li><strong>No official release.</strong> The GitHub releases page holds automated &ldquo;VM acceptance&rdquo; pre-releases. They are test builds for virtual machines, not for installing.</li>
      <li><strong>Nothing is signed.</strong> No installer is provided.</li>
      <li><strong>No licence.</strong> The repository is public, but it has no licence file. It is not open source, and no permission to copy, change or redistribute the code has been granted.</li>
      <li><strong>Expect change.</strong> Settings, layouts and the plugin SDK may change without notice.</li>
    </ul>
  </section>
</main>
<footer>SubZeroDev.WindowManager by <a href="https://subzerodev.com/">SubZeroDev</a></footer>
`;

export default defineLandingPage({
  styles: ["site/page.css"],
  routes: [
    {
      path: "/",
      body,
      metadata: {
        title: "SubZeroDev.WindowManager: a desktop environment for Windows 11",
        description:
          "Pre-release C# desktop environment for Windows 11: panels, launcher, themes and plugins, beside Explorer or as your shell.",
        canonicalUrl: "https://window-manager.subzerodev.com/",
        icons: [{ rel: "icon", href: "/mark.svg", type: "image/svg+xml" }],
      },
    },
  ],
});
