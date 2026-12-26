from datetime import datetime

from flask import (
    Flask,
    render_template,
    redirect,
    url_for,
    flash,
    abort
)

import mysql.connector

from config import Config
from database import get_db_connection
from routes.auth import init_auth, ensure_admin
from routes.dashboard import dashboard_bp
from flask_wtf.csrf import CSRFProtect

from routes.sach import sach_bp
from routes.cuonsach import cuonsach_bp
from routes.docgia import docgia_bp
from routes.tacgia import tacgia_bp
from routes.theloai import theloai_bp
from routes.nhanvien import nhanvien_bp
from routes.phieumuon import phieumuon_bp
from routes.quahan import quahan_bp
from routes.thongke import thongke_bp

# =====================================
# 1. KHỞI TẠO ỨNG DỤNG
# =====================================

app = Flask(__name__)
app.config.from_object(Config)

if not app.config.get("SECRET_KEY"):
    raise RuntimeError(
        "SECRET_KEY chưa được cấu hình trong file .env"
    )

csrf = CSRFProtect(app)

init_auth(app)
app.register_blueprint(dashboard_bp)
app.register_blueprint(sach_bp)
app.register_blueprint(cuonsach_bp)
app.register_blueprint(docgia_bp)
app.register_blueprint(tacgia_bp)
app.register_blueprint(theloai_bp)
app.register_blueprint(nhanvien_bp)
app.register_blueprint(phieumuon_bp)
app.register_blueprint(quahan_bp)
app.register_blueprint(thongke_bp)

# =====================================
# 2. BIẾN DÙNG CHUNG CHO TEMPLATE
# =====================================

@app.context_processor
def inject_global_variables():

    return {
        "current_year": datetime.now().year
    }


# =====================================
# 3. TRANG TỔNG QUAN
# =====================================

app.add_url_rule(
    "/",
    endpoint="index",
    build_only=True
)


# =====================================
# 4. DANH SÁCH ĐẦU SÁCH & CUỐN SÁCH
# =====================================

app.add_url_rule(
    "/sach/",
    endpoint="sach_list",
    build_only=True
)

app.add_url_rule(
    "/cuonsach/",
    endpoint="cuonsach_list",
    build_only=True
)


# =====================================
# 5. CÁC TRANG CHỨC NĂNG TẠM THỜI
# =====================================

MODULES = {
    "muon-tra": "Quản lý mượn - trả sách",
    "qua-han": "Danh sách sách quá hạn",
    "thong-ke": "Báo cáo thống kê"
}



@app.route("/module/<slug>")
def module_page(slug):

    # Kiểm tra module có tồn tại không
    if slug not in MODULES:

        abort(404)

    # Các module chỉ dành cho ADMIN
    admin_only_modules = {
        "nhan-vien"
    }

    # Kiểm tra quyền nếu truy cập
    # module dành riêng cho ADMIN
    if slug in admin_only_modules:

        denied_response = ensure_admin()

        if denied_response is not None:

            return denied_response

    # Hiển thị trang module
    return render_template(
        "placeholder.html",
        module_title=MODULES[slug],
        active_menu=slug
    )



# =====================================
# 6. KIỂM THỬ FLASH MESSAGE
# =====================================

@app.route("/test-flash/<category>")
def test_flash(category):

    # Chỉ cho phép kiểm thử ở chế độ debug
    if not app.debug:
        abort(404)

    messages = {
        "success": "Kiểm thử thông báo thành công!",
        "danger": "Kiểm thử thông báo lỗi!",
        "warning": "Kiểm thử thông báo cảnh báo!",
        "info": "Kiểm thử thông báo thông tin!"
    }

    if category not in messages:
        abort(404)

    flash(messages[category], category)

    return redirect(url_for("index"))




# ==========================================
# ERROR HANDLER - HTTP 403 FORBIDDEN
# ==========================================

@app.errorhandler(403)
def forbidden(error):

    return render_template(
        "errors/403.html",
        active_menu=None
    ), 403


# =====================================
# 7. KHỞI CHẠY ỨNG DỤNG
# =====================================

if __name__ == "__main__":

    app.run(
        host="127.0.0.1",
        port=5000,
        debug=True
    )