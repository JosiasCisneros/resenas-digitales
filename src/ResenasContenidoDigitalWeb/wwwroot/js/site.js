(() => {
    const root = document.documentElement;
    const key = "resenas-tema";
    const prefersLight = window.matchMedia?.("(prefers-color-scheme: light)");
    let choice;

    try {
        choice = localStorage.getItem(key);
    } catch {
        // El tema sigue funcionando durante esta visita si el almacenamiento está bloqueado.
    }

    if (choice !== "light" && choice !== "dark") {
        choice = null;
    }

    const applyTheme = () => {
        root.dataset.bsTheme = choice ?? (prefersLight?.matches ? "light" : "dark");
    };

    applyTheme();

    document.addEventListener("DOMContentLoaded", () => {
        const picker = document.getElementById("themePicker");
        const buttons = picker.querySelectorAll("[data-theme-choice]");

        const updateButtons = () => {
            buttons.forEach(button => {
                button.setAttribute("aria-pressed", String(button.dataset.themeChoice === root.dataset.bsTheme));
            });
        };

        buttons.forEach(button => {
            button.addEventListener("click", () => {
                choice = button.dataset.themeChoice;
                applyTheme();
                updateButtons();

                try {
                    localStorage.setItem(key, choice);
                } catch {
                    // La selección aplicada sigue disponible en la página actual.
                }
            });
        });

        prefersLight?.addEventListener?.("change", () => {
            if (!choice) {
                applyTheme();
                updateButtons();
            }
        });

        updateButtons();
        picker.hidden = false;
        enableNavigation();
        enablePasswordVisibility();
    });

    function enablePasswordVisibility() {
        document.querySelectorAll("[data-password-toggle]").forEach(button => {
            const input = document.getElementById(button.getAttribute("aria-controls"));

            if (!input || input.type !== "password") {
                return;
            }

            button.addEventListener("click", () => {
                const visible = input.type === "password";
                input.type = visible ? "text" : "password";
                button.setAttribute("aria-label", visible ? "Ocultar contraseña" : "Mostrar contraseña");
                button.toggleAttribute("data-password-visible", visible);
            });

            button.hidden = false;
        });
    }

    function enableNavigation() {
        const Collapse = window.bootstrap?.Collapse;
        const menu = document.getElementById("mainNavbar");
        const toggle = document.getElementById("navToggle");

        if (!Collapse || !menu || !toggle) {
            return;
        }

        root.classList.add("nav-enhanced");
        const navigation = toggle.closest("nav");
        const collapse = Collapse.getOrCreateInstance(menu, { toggle: false });

        navigation.addEventListener("keydown", event => {
            if (event.key === "Escape" && toggle.offsetWidth > 0 && menu.classList.contains("show")
                && !menu.querySelector(".dropdown-menu.show")) {
                event.preventDefault();
                toggle.focus();
                collapse.hide();
            }
        });

        navigation.addEventListener("focusout", event => {
            if (event.relatedTarget && !navigation.contains(event.relatedTarget) && toggle.offsetWidth > 0) {
                collapse.hide();
            }
        });
    }
})();
