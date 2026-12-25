
import re
import time

from functools import wraps

import mysql.connector

from flask import (
    Blueprint,
    render_template,
    request,
    redirect,
    url_for,
    flash,
    session,
    g,
    current_app,
    abort
)

from werkzeug.security import (
    generate_password_hash,
    check_password_hash
)

from database import get_db_connection


# ==========================================
# 1. AUTH BLUEPRINT
# ==========================================

auth_bp = Blueprint(
    "auth",
    __name__,
    url_prefix="/auth"
)


# Hash giả để giảm chênh lệch thời gian xử lý
# giữa tài khoản tồn tại và không tồn tại.
# Không phải mật khẩu ADMIN.

DUMMY_PASSWORD_HASH = generate_password_hash(
    "mini-library-dummy-password",
    method="scrypt"
)


# ==========================================
# 2. DATABASE HELPER
# ==========================================

def fetch_one(query, params):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(query, params)

        return cursor.fetchone()

    finally:

        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ==========================================
# 3. TIM TAI KHOAN THEO USERNAME
# ==========================================

def get_account_by_username(username):

    query = """
        SELECT
            tk.MaTaiKhoan,
            tk.MaNhanVien,
            tk.TenDangNhap,
            tk.MatKhauHash,
            tk.VaiTro,
            tk.TrangThai,
            nv.HoTen
        FROM TAIKHOAN AS tk
        INNER JOIN NHANVIEN AS nv
            ON tk.MaNhanVien = nv.MaNhanVien
        WHERE tk.TenDangNhap = %s
        LIMIT 1
    """

    return fetch_one(
        query,
        (username,)
    )


# ==========================================
# 4. TIM TAI KHOAN THEO ID
# ==========================================

def get_account_by_id(account_id):

    query = """
        SELECT
            tk.MaTaiKhoan,
            tk.MaNhanVien,
            tk.TenDangNhap,
            tk.VaiTro,
            tk.TrangThai,
            nv.HoTen
        FROM TAIKHOAN AS tk
        INNER JOIN NHANVIEN AS nv
            ON tk.MaNhanVien = nv.MaNhanVien
        WHERE tk.MaTaiKhoan = %s
        LIMIT 1
    """

    return fetch_one(
        query,
        (account_id,)
    )


# ==========================================
# 5. KIEM TRA NGUOI DUNG DANG NHAP
# ==========================================

def load_logged_in_user():

    g.current_user = None

    account_id = session.get("account_id")

    # Chưa đăng nhập
    if account_id is None:
        return

    login_at = session.get("login_at")

    # Kiểm tra thời điểm đăng nhập
    if not isinstance(login_at, (int, float)):

        session.clear()

        return

    max_session_seconds = current_app.config[
        "AUTH_MAX_SESSION_SECONDS"
    ]

    # Kiểm tra thời hạn tuyệt đối
    if time.time() - login_at >= max_session_seconds:

        session.clear()

        flash(
            "Phiên đăng nhập đã hết hạn. "
            "Vui lòng đăng nhập lại.",
            "warning"
        )

        return

    # Kiểm tra tài khoản trong MySQL
    try:

        account = get_account_by_id(
            account_id
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Không thể kiểm tra phiên đăng nhập."
        )

        abort(503)

    # Tài khoản đã bị xóa
    if account is None:

        session.clear()

        flash(
            "Phiên đăng nhập không còn hợp lệ.",
            "warning"
        )

        return

    # Tài khoản đã bị khóa
    if account["TrangThai"] != "HoatDong":

        session.clear()

        flash(
            "Tài khoản không còn được phép truy cập.",
            "warning"
        )

        return

    # Kiểm tra vai trò hợp lệ
    if account["VaiTro"] not in (
        "ADMIN",
        "STAFF"
    ):

        session.clear()

        flash(
            "Tài khoản không có quyền truy cập.",
            "danger"
        )

        return

    # Chỉ tồn tại trong request hiện tại
    g.current_user = account


# ==========================================
# 6. DECORATOR LOGIN_REQUIRED
# ==========================================

def login_required(view_function):

    @wraps(view_function)
    def wrapped_view(*args, **kwargs):

        if g.get("current_user") is None:

            flash(
                "Vui lòng đăng nhập để tiếp tục.",
                "warning"
            )

            return redirect(
                url_for("auth.login")
            )

        return view_function(
            *args,
            **kwargs
        )

    return wrapped_view


# ==========================================
# AUTHORIZATION - ADMIN PERMISSION
# ==========================================

def ensure_admin():

    user = g.get("current_user")

    # Người dùng chưa đăng nhập
    if user is None:

        flash(
            "Vui lòng đăng nhập để tiếp tục.",
            "warning"
        )

        return redirect(
            url_for("auth.login")
        )

    # Người dùng đã đăng nhập
    # nhưng không có quyền ADMIN
    if user.get("VaiTro") != "ADMIN":

        abort(403)

    # Có quyền ADMIN
    return None


# ==========================================
# DECORATOR ADMIN_REQUIRED
# ==========================================

def admin_required(view_function):

    @wraps(view_function)
    def wrapped_view(*args, **kwargs):

        denied_response = ensure_admin()

        if denied_response is not None:

            return denied_response

        return view_function(
            *args,
            **kwargs
        )

    return wrapped_view



# ==========================================
# 7. BAO VE ROUTE TOAN HE THONG
# ==========================================

def require_authenticated_user():

    # Không can thiệp vào URL không tồn tại
    # hoặc HTTP Method không hợp lệ.
    if request.endpoint is None:
        return

    public_endpoints = {
        "auth.login",
        "static"
    }

    # Các endpoint được truy cập công khai
    if request.endpoint in public_endpoints:
        return

    # Tất cả endpoint còn lại cần đăng nhập
    if g.get("current_user") is None:

        flash(
            "Vui lòng đăng nhập để sử dụng hệ thống.",
            "warning"
        )

        return redirect(
            url_for("auth.login")
        )


# ==========================================
# 8. DANG NHAP
# ==========================================

@auth_bp.route(
    "/login",
    methods=["GET", "POST"]
)
def login():

    # Người dùng đã đăng nhập
    if g.get("current_user") is not None:

        return redirect(
            url_for("dashboard.index")
        )

    username = ""

    if request.method == "POST":

        username = request.form.get(
            "username",
            ""
        ).strip().lower()

        password = request.form.get(
            "password",
            ""
        )

        # ----------------------------------
        # Validation
        # ----------------------------------

        if not username or not password:

            flash(
                "Vui lòng nhập đầy đủ "
                "tên đăng nhập và mật khẩu.",
                "warning"
            )

            return render_template(
                "auth/login.html",
                username=username
            )

        if (
            not re.fullmatch(
                r"[a-z0-9_.-]{3,50}",
                username
            )
            or len(password) > 128
        ):

            flash(
                "Tên đăng nhập hoặc mật khẩu "
                "không chính xác.",
                "danger"
            )

            return render_template(
                "auth/login.html",
                username=username[:50]
            )

        # ----------------------------------
        # Tim tai khoan
        # ----------------------------------

        try:

            account = get_account_by_username(
                username
            )

        except mysql.connector.Error:

            current_app.logger.exception(
                "Lỗi database khi đăng nhập."
            )

            flash(
                "Hệ thống tạm thời không thể "
                "xử lý đăng nhập. "
                "Vui lòng thử lại sau.",
                "danger"
            )

            return render_template(
                "auth/login.html",
                username=username
            ), 503

        # ----------------------------------
        # Xac minh mat khau
        # ----------------------------------

        password_hash = (
            account["MatKhauHash"]
            if account
            else DUMMY_PASSWORD_HASH
        )

        try:

            password_valid = check_password_hash(
                password_hash,
                password
            )

        except (ValueError, TypeError):

            password_valid = False

        # ----------------------------------
        # Kiem tra thong tin dang nhap
        # ----------------------------------

        if not account or not password_valid:

            flash(
                "Tên đăng nhập hoặc mật khẩu "
                "không chính xác.",
                "danger"
            )

            return render_template(
                "auth/login.html",
                username=username
            )

        # ----------------------------------
        # Kiem tra trang thai tai khoan
        # ----------------------------------

        if account["TrangThai"] != "HoatDong":

            flash(
                "Tài khoản không được phép "
                "đăng nhập. Vui lòng liên hệ "
                "quản trị viên.",
                "danger"
            )

            return render_template(
                "auth/login.html",
                username=username
            )

        # ----------------------------------
        # Kiem tra vai tro
        # ----------------------------------

        if account["VaiTro"] not in (
            "ADMIN",
            "STAFF"
        ):

            flash(
                "Tài khoản không có quyền truy cập.",
                "danger"
            )

            return render_template(
                "auth/login.html",
                username=username
            )

        # ----------------------------------
        # Khoi tao Session moi
        # ----------------------------------

        session.clear()

        session.permanent = True

        session["account_id"] = account[
            "MaTaiKhoan"
        ]

        session["login_at"] = int(
            time.time()
        )

        flash(
            f'Đăng nhập thành công! '
            f'Xin chào {account["HoTen"]}.',
            "success"
        )

        return redirect(
            url_for("dashboard.index")
        )

    # GET: Hien thi giao dien dang nhap
    return render_template(
        "auth/login.html",
        username=username
    )


# ==========================================
# 9. DANG XUAT
# ==========================================

@auth_bp.route(
    "/logout",
    methods=["POST"]
)
@login_required
def logout():

    session.clear()

    flash(
        "Bạn đã đăng xuất khỏi hệ thống.",
        "success"
    )

    return redirect(
        url_for("auth.login")
    )


# ==========================================
# 10. KHOI TAO AUTHENTICATION
# ==========================================

def init_auth(app):

    app.register_blueprint(auth_bp)

    # Thứ tự đăng ký rất quan trọng
    app.before_request(load_logged_in_user)

    app.before_request(
        require_authenticated_user
    )

    # Hạn chế trình duyệt lưu cache
    # các trang chứa thông tin nội bộ.
    @app.after_request
    def prevent_sensitive_page_cache(response):

        if request.endpoint != "static":

            response.headers[
                "Cache-Control"
            ] = "no-store"

        return response
