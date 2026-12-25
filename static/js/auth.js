
document.addEventListener(
    "DOMContentLoaded",
    function () {

        const passwordInput =
            document.getElementById("password");

        const togglePassword =
            document.getElementById("togglePassword");

        const passwordIcon =
            document.getElementById("passwordIcon");


        if (
            !passwordInput ||
            !togglePassword ||
            !passwordIcon
        ) {
            return;
        }


        togglePassword.addEventListener(
            "click",
            function () {

                const isHidden =
                    passwordInput.type === "password";


                passwordInput.type =
                    isHidden ? "text" : "password";


                passwordIcon.classList.toggle(
                    "bi-eye",
                    !isHidden
                );

                passwordIcon.classList.toggle(
                    "bi-eye-slash",
                    isHidden
                );


                togglePassword.setAttribute(
                    "aria-label",
                    isHidden
                        ? "Ẩn mật khẩu"
                        : "Hiển thị mật khẩu"
                );

                togglePassword.setAttribute(
                    "aria-pressed",
                    String(isHidden)
                );

            }
        );

    }
);
