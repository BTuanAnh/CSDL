
document.addEventListener("DOMContentLoaded", function () {

    const appWrapper = document.getElementById("appWrapper");

    const sidebarToggle = document.getElementById("sidebarToggle");

    const sidebarOverlay = document.getElementById("sidebarOverlay");

    const sidebar = document.getElementById("sidebar");

    const mobileScreen = window.matchMedia(
        "(max-width: 991.98px)"
    );

    // Kiểm tra các phần tử cần thiết
    if (!appWrapper || !sidebarToggle ||
        !sidebarOverlay || !sidebar) {
        return;
    }

    // Cập nhật trạng thái nút menu
    function updateToggleState() {

        const expanded = mobileScreen.matches
            ? appWrapper.classList.contains("sidebar-open")
            : !appWrapper.classList.contains("sidebar-collapsed");

        sidebarToggle.setAttribute(
            "aria-expanded",
            String(expanded)
        );
    }

    // Khôi phục trạng thái Sidebar
    const savedState = localStorage.getItem(
        "miniLibrarySidebar"
    );

    if (savedState === "collapsed") {
        appWrapper.classList.add("sidebar-collapsed");
    }

    // Đóng Sidebar trên màn hình nhỏ
    function closeMobileSidebar() {

        appWrapper.classList.remove("sidebar-open");

        updateToggleState();
    }

    // Xử lý khi nhấn nút menu
    sidebarToggle.addEventListener("click", function () {

        if (mobileScreen.matches) {

            appWrapper.classList.toggle("sidebar-open");

        } else {

            appWrapper.classList.toggle("sidebar-collapsed");

            const isCollapsed = appWrapper.classList.contains(
                "sidebar-collapsed"
            );

            localStorage.setItem(
                "miniLibrarySidebar",
                isCollapsed ? "collapsed" : "expanded"
            );
        }

        updateToggleState();
    });

    // Đóng Sidebar khi nhấn vùng bên ngoài
    sidebarOverlay.addEventListener(
        "click",
        closeMobileSidebar
    );

    // Đóng Sidebar khi chọn menu trên điện thoại
    sidebar.querySelectorAll(".sidebar-link").forEach(
        function (link) {

            link.addEventListener("click", function () {

                if (mobileScreen.matches) {
                    closeMobileSidebar();
                }

            });
        }
    );

    // Đóng Sidebar bằng phím Escape
    document.addEventListener("keydown", function (event) {

        if (event.key === "Escape") {
            closeMobileSidebar();
        }

    });

    // Xử lý khi kích thước màn hình thay đổi
    mobileScreen.addEventListener("change", function () {

        closeMobileSidebar();

    });

    // Khởi tạo trạng thái
    updateToggleState();

});
