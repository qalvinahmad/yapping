const repo = "https://github.com/qalvinahmad/yapping";

export const links = {
  repo,
  app: "/app/",
  author: "https://github.com/qalvinahmad",
  contributing: `${repo}/blob/main/CONTRIBUTING.md`,
  issues: `${repo}/issues`,
  docs: `${repo}/tree/main/docs`,
  license: `${repo}/blob/main/LICENSE`,
  source: (path: string) => `${repo}/tree/main/${path}`,
};
