const platform = navigator.userAgentData?.platform || navigator.platform || "";
const isMac = /mac/i.test(platform);
const isWindows = /win/i.test(platform);
const root = document.documentElement;
const toggle = document.querySelector("[data-lang-toggle]");
const downloadButtons = document.querySelectorAll("[data-label-zh]");

const savedLanguage = localStorage.getItem("copytrail-language");
let currentLanguage = savedLanguage || "zh";

function applyLanguage(language) {
  currentLanguage = language === "en" ? "en" : "zh";
  root.dataset.lang = currentLanguage;
  root.lang = currentLanguage === "zh" ? "zh-CN" : "en";
  localStorage.setItem("copytrail-language", currentLanguage);

  if (toggle) {
    toggle.textContent = currentLanguage === "zh" ? "EN" : "中";
    toggle.setAttribute("aria-label", currentLanguage === "zh" ? "Switch to English" : "切换到中文");
  }

  downloadButtons.forEach((button) => {
    const recommendedKey = `recommended${currentLanguage === "zh" ? "Zh" : "En"}`;
    const labelKey = `label${currentLanguage === "zh" ? "Zh" : "En"}`;
    const isRecommended =
      (isMac && button.dataset.download === "mac") ||
      (isWindows && button.dataset.download === "windows");
    button.textContent = isRecommended && button.dataset[recommendedKey]
      ? button.dataset[recommendedKey]
      : button.dataset[labelKey];
  });
}

toggle?.addEventListener("click", () => {
  applyLanguage(currentLanguage === "zh" ? "en" : "zh");
});

applyLanguage(currentLanguage);
