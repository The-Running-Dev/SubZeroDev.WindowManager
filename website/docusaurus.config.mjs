const repository = "https://github.com/The-Running-Dev/SubZeroDev.WindowManager";

// docs/ is read both here and on GitHub. A link that leaves docs/, or names a
// developer record this site does not publish, points at the file on GitHub.
const outsideDocs = /\]\(\.\.\//g;
const unpublished = /\]\((?=acceptance|budgets\.md|taskbar-backchannel-experiment\.md|test-matrix\.md)/g;

export default {
  title: "SubZeroDev.WindowManager",
  tagline: "A desktop environment for Windows 11, in development",
  url: "https://window-manager.subzerodev.com",
  baseUrl: "/",
  trailingSlash: true,
  onBrokenLinks: "throw",
  onBrokenAnchors: "throw",
  favicon: "mark.svg",
  markdown: {
    format: "detect",
    preprocessor: ({ fileContent }) =>
      fileContent
        .replace(outsideDocs, `](${repository}/blob/main/`)
        .replace(unpublished, `](${repository}/blob/main/docs/`),
    hooks: { onBrokenMarkdownLinks: "throw" },
  },
  presets: [
    [
      "classic",
      {
        docs: {
          path: "../docs",
          routeBasePath: "docs",
          include: ["quick-start.md", "replacement-mode.md", "samples.md", "release.md"],
          sidebarPath: "./sidebars.mjs",
          breadcrumbs: false,
        },
        blog: false,
        pages: false,
        theme: { customCss: "./docs.css" },
      },
    ],
  ],
  themeConfig: {
    colorMode: { defaultMode: "light", respectPrefersColorScheme: true },
    navbar: {
      // The long name crowds the bar on a phone; the logo carries it home.
      title: "WindowManager",
      // The home page is the landing page, merged in after this build.
      logo: { alt: "", src: "mark.svg", href: "pathname:///", target: "_self" },
      items: [
        { type: "docSidebar", sidebarId: "docs", label: "Docs", position: "left" },
        { href: repository, label: "GitHub", position: "right" },
      ],
    },
  },
};
