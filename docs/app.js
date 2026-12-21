const rows = [
  [["Esc",1.5],"F1","F2","F3","F4","F5","F6","F7","F8","F9","F10","F11","F12"],
  ["`","1","2","3","4","5","6","7","8","9","0","-","=",["Back",1.8]],
  [["Tab",1.5],"Q","W","E","R","T","Y","U","I","O","P","[","]",["\\",1.3]],
  [["Caps",1.9],"A","S","D","F","G","H","J","K","L",";","'",["Enter",2]],
  [["Shift",2.4],"Z","X","C","V","B","N","M",",",".","/",["Shift",2.4]],
  [["Ctrl",1.5],["Alt",1.3],["Win",1.3],["Space",7],["Alt",1.3],["Ctrl",1.5]]
];
const keyboard = document.querySelector("#keyboard");
rows.forEach(row => {
  const line = document.createElement("div");
  line.className = "keyrow";
  row.forEach(item => {
    const [label, width] = Array.isArray(item) ? item : [item, 1];
    const key = document.createElement("span");
    key.className = "key" + (Array.isArray(item) || /^F\d/.test(label) ? " mod" : "") + (label === "Caps" ? " active" : "");
    key.style.setProperty("--w", width);
    key.textContent = label;
    line.append(key);
  });
  keyboard.append(line);
});
const tabs = [...document.querySelectorAll('[role="tab"]')];
function selectTab(tab) {
  tabs.forEach(t => {
    const selected = t === tab;
    t.setAttribute("aria-selected", String(selected));
    t.tabIndex = selected ? 0 : -1;
    document.getElementById(t.getAttribute("aria-controls")).hidden = !selected;
  });
}
tabs.forEach((tab, index) => {
  tab.addEventListener("click", () => selectTab(tab));
  tab.addEventListener("keydown", event => {
    if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
    event.preventDefault();
    const next = event.key === "Home" ? 0 : event.key === "End" ? tabs.length - 1 : (index + (event.key === "ArrowRight" ? 1 : -1) + tabs.length) % tabs.length;
    selectTab(tabs[next]);
    tabs[next].focus();
  });
});
selectTab(tabs[0]);
document.querySelector("#output").addEventListener("change", event => {
  document.querySelector("#output-key").textContent = event.target.value;
});
document.querySelector("#speed").addEventListener("input", event => {
  document.querySelector("#speed-value").textContent = event.target.value + "%";
});
document.querySelector("#reverse").addEventListener("change", event => {
  document.querySelector("#wheel-state").textContent = "현재 방향 · " + (event.target.checked ? "반전" : "기본");
});
