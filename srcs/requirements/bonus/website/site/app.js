// The list of services, rendered and filtered in the browser.
const services = [
  { name: "nginx",     kind: "mandatory", what: "TLS entry point, port 443" },
  { name: "wordpress", kind: "mandatory", what: "WordPress + php-fpm, port 9000" },
  { name: "mariadb",   kind: "mandatory", what: "Database, port 3306" },
  { name: "redis",     kind: "bonus",     what: "Object cache for WordPress" },
  { name: "ftp",       kind: "bonus",     what: "vsftpd on the WordPress volume" },
  { name: "adminer",   kind: "bonus",     what: "Database admin at /adminer/" },
  { name: "website",   kind: "bonus",     what: "This static page at /site/" },
  { name: "backup",    kind: "bonus",     what: "Daily database dumps with cron" },
];

const list = document.getElementById("services");

function render(filter) {
  list.replaceChildren(
    ...services
      .filter((s) => filter === "all" || s.kind === filter)
      .map((s) => {
        const li = document.createElement("li");
        li.className = s.kind;
        const name = document.createElement("b");
        name.textContent = s.name;
        const what = document.createElement("small");
        what.textContent = s.what;
        li.append(name, what);
        return li;
      })
  );
}

document.querySelectorAll(".filters button").forEach((button) => {
  button.addEventListener("click", () => {
    document.querySelector(".filters .active").classList.remove("active");
    button.classList.add("active");
    render(button.dataset.filter);
  });
});

render("all");
document.getElementById("now").textContent = new Date().toLocaleString();
