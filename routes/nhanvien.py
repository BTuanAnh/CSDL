import re

from datetime import date

from flask import (
    Blueprint,
    render_template,
    request,
    abort,
    current_app,
    g,
    redirect,
    url_for,
    flash
)

import mysql.connector

from werkzeug.security import generate_password_hash

from database import get_db_connection
from routes.auth import ensure_admin


# ==================================================
# 1. KHOI TAO BLUEPRINT VA CAU HINH
# ==================================================

nhanvien_bp = Blueprint(
    "nhanvien",
    __name__,
    url_prefix="/nhanvien"
)

PER_PAGE = 10

GIOI_TINH_OPTIONS = (
    "Nam",
    "Nu",
    "Khac"
)

VAI_TRO_OPTIONS = (
    "ADMIN",
    "STAFF",
    "ChuaCo"
)

TRANG_THAI_OPTIONS = (
    "HoatDong",
    "BiKhoa",
    "ChuaCo"
)

# ==================================================
# CAU HINH VALIDATION THEM NHAN VIEN
# ==================================================

MIN_USERNAME_LENGTH = 4
MAX_USERNAME_LENGTH = 50

MIN_PASSWORD_LENGTH = 12
MAX_PASSWORD_LENGTH = 128

EMPLOYEE_CODE_PATTERN = r"NV[0-9]{3,8}"

ACCOUNT_CODE_PATTERN = r"TK[0-9]{3,8}"

USERNAME_PATTERN = r"[a-z0-9._-]+"

PHONE_PATTERN = r"0[0-9]{9}"

EMAIL_PATTERN = r"[^@\s]+@[^@\s]+\.[^@\s]+"


# ==================================================
# 2. BAO VE TOAN BO BLUEPRINT
# ==================================================

@nhanvien_bp.before_request
def require_admin_access():
    return ensure_admin()


# ==================================================
# 3. HAM DONG KET NOI DATABASE
# ==================================================

def close_db(cursor, connection):

    try:
        if cursor is not None:
            cursor.close()

    finally:
        if connection is not None:
            connection.close()


# ==================================================
# 4. HAM DOC THAM SO TIM KIEM VA BO LOC
# ==================================================

def get_filters():

    q = request.args.get("q", "").strip()[:255]

    gioitinh = request.args.get(
        "gioitinh", ""
    ).strip()

    vaitro = request.args.get(
        "vaitro", ""
    ).strip()

    trangthai = request.args.get(
        "trangthai", ""
    ).strip()

    page = request.args.get(
        "page",
        default=1,
        type=int
    )

    # Chi chap nhan cac gia tri hop le
    if gioitinh not in GIOI_TINH_OPTIONS:
        gioitinh = ""

    if vaitro not in VAI_TRO_OPTIONS:
        vaitro = ""

    if trangthai not in TRANG_THAI_OPTIONS:
        trangthai = ""

    # Trang nho nhat la 1
    page = max(1, page)

    return {
        "q": q,
        "gioitinh": gioitinh,
        "vaitro": vaitro,
        "trangthai": trangthai,
        "page": page
    }


# ==================================================
# 5. HAM XAY DUNG DIEU KIEN WHERE
# ==================================================

def build_where_clause(filters):

    conditions = ["1 = 1"]
    params = []

    # Tim kiem theo tu khoa
    if filters["q"]:

        keyword = f"%{filters['q']}%"

        conditions.append("""
            (
                nv.MaNhanVien LIKE %s
                OR nv.HoTen LIKE %s
                OR nv.Email LIKE %s
                OR nv.SoDienThoai LIKE %s
                OR tk.TenDangNhap LIKE %s
            )
        """)

        params.extend([keyword] * 5)

    # Loc theo gioi tinh
    if filters["gioitinh"]:

        conditions.append(
            "nv.GioiTinh = %s"
        )

        params.append(
            filters["gioitinh"]
        )

    # Loc theo vai tro
    if filters["vaitro"] == "ChuaCo":

        conditions.append(
            "tk.MaTaiKhoan IS NULL"
        )

    elif filters["vaitro"]:

        conditions.append(
            "tk.VaiTro = %s"
        )

        params.append(
            filters["vaitro"]
        )

    # Loc theo trang thai tai khoan
    if filters["trangthai"] == "ChuaCo":

        conditions.append(
            "tk.MaTaiKhoan IS NULL"
        )

    elif filters["trangthai"]:

        conditions.append(
            "tk.TrangThai = %s"
        )

        params.append(
            filters["trangthai"]
        )

    where_clause = (
        " WHERE " + " AND ".join(conditions)
    )

    return where_clause, params


# ==================================================
# 6. THONG KE TONG QUAN NHAN VIEN
# ==================================================

def get_employee_stats(cursor):

    cursor.execute("""
        SELECT
            COUNT(nv.MaNhanVien) AS TongNhanVien,

            COUNT(
                CASE
                    WHEN tk.TrangThai = 'HoatDong'
                    THEN 1
                END
            ) AS TaiKhoanHoatDong,

            COUNT(
                CASE
                    WHEN tk.TrangThai = 'BiKhoa'
                    THEN 1
                END
            ) AS TaiKhoanBiKhoa,

            COUNT(
                CASE
                    WHEN tk.MaTaiKhoan IS NULL
                    THEN 1
                END
            ) AS ChuaCoTaiKhoan

        FROM NHANVIEN nv

        LEFT JOIN TAIKHOAN tk
            ON nv.MaNhanVien = tk.MaNhanVien
    """)

    return cursor.fetchone()


# ==================================================
# 7. DEM NHAN VIEN THEO BO LOC
# ==================================================

def count_employees(
    cursor,
    where_clause,
    params
):

    sql = """
        SELECT
            COUNT(nv.MaNhanVien) AS Total

        FROM NHANVIEN nv

        LEFT JOIN TAIKHOAN tk
            ON nv.MaNhanVien = tk.MaNhanVien
    """

    sql += where_clause

    cursor.execute(
        sql,
        tuple(params)
    )

    result = cursor.fetchone()

    return result["Total"]


# ==================================================
# 8. TRUY VAN DANH SACH NHAN VIEN
# ==================================================

def get_employees(
    cursor,
    where_clause,
    params,
    limit,
    offset
):

    sql = """
        SELECT
            nv.MaNhanVien,
            nv.HoTen,
            nv.NgaySinh,
            nv.GioiTinh,
            nv.SoDienThoai,
            nv.Email,
            nv.DiaChi,

            tk.MaTaiKhoan,
            tk.TenDangNhap,
            tk.VaiTro,
            tk.TrangThai,
            tk.NgayTao,

            (
                SELECT COUNT(*)
                FROM PHIEUMUON pm
                WHERE pm.MaNhanVien = nv.MaNhanVien
            ) AS SoPhieuMuon

        FROM NHANVIEN nv

        LEFT JOIN TAIKHOAN tk
            ON nv.MaNhanVien = tk.MaNhanVien
    """

    sql += where_clause

    sql += """
        ORDER BY nv.MaNhanVien ASC

        LIMIT %s OFFSET %s
    """

    query_params = params + [
        limit,
        offset
    ]

    cursor.execute(
        sql,
        tuple(query_params)
    )

    return cursor.fetchall()


# ==================================================
# 9. TRUY VAN CHI TIET MOT NHAN VIEN
# ==================================================

def get_employee_by_id(
    cursor,
    ma_nhan_vien
):

    cursor.execute("""
        SELECT
            nv.MaNhanVien,
            nv.HoTen,
            nv.NgaySinh,
            nv.GioiTinh,
            nv.SoDienThoai,
            nv.Email,
            nv.DiaChi,

            tk.MaTaiKhoan,
            tk.TenDangNhap,
            tk.VaiTro,
            tk.TrangThai,
            tk.NgayTao

        FROM NHANVIEN nv

        LEFT JOIN TAIKHOAN tk
            ON nv.MaNhanVien = tk.MaNhanVien

        WHERE nv.MaNhanVien = %s
    """, (ma_nhan_vien,))

    return cursor.fetchone()


# ==================================================
# 10. THONG KE NGHIEP VU CUA NHAN VIEN
# ==================================================

def get_employee_loan_stats(
    cursor,
    ma_nhan_vien
):

    cursor.execute("""
        SELECT

            COUNT(
                DISTINCT pm.MaPhieu
            ) AS TongPhieuMuon,

            COUNT(
                ct.MaChiTiet
            ) AS TongLuotMuon,

            COUNT(
                CASE
                    WHEN ct.MaChiTiet IS NOT NULL
                        AND ct.NgayTra IS NULL
                    THEN 1
                END
            ) AS DangMuon,

            COUNT(
                CASE
                    WHEN ct.NgayTra IS NOT NULL
                    THEN 1
                END
            ) AS DaTra,

            COUNT(
                CASE
                    WHEN ct.MaChiTiet IS NOT NULL
                        AND ct.NgayTra IS NULL
                        AND pm.HanTra < CURDATE()
                    THEN 1
                END
            ) AS QuaHan,

            COUNT(
                DISTINCT CASE
                    WHEN ct.MaChiTiet IS NOT NULL
                        AND ct.NgayTra IS NULL
                    THEN pm.MaPhieu
                END
            ) AS PhieuChuaHoanTat

        FROM PHIEUMUON pm

        LEFT JOIN CHITIETMUON ct
            ON pm.MaPhieu = ct.MaPhieu

        WHERE pm.MaNhanVien = %s

    """, (ma_nhan_vien,))

    return cursor.fetchone()


# ==================================================
# 11. LICH SU LAP PHIEU MUON
# ==================================================

def get_employee_loan_history(
    cursor,
    ma_nhan_vien
):

    cursor.execute("""
        SELECT
            pm.MaPhieu,
            pm.MaDocGia,
            dg.HoTen AS TenDocGia,
            pm.NgayMuon,
            pm.HanTra,

            COUNT(
                ct.MaChiTiet
            ) AS SoCuonSach,

            COUNT(
                CASE
                    WHEN ct.NgayTra IS NOT NULL
                    THEN 1
                END
            ) AS SoCuonDaTra,

            COUNT(
                CASE
                    WHEN ct.MaChiTiet IS NOT NULL
                        AND ct.NgayTra IS NULL
                    THEN 1
                END
            ) AS SoCuonChuaTra,

            COUNT(
                CASE
                    WHEN ct.MaChiTiet IS NOT NULL
                        AND ct.NgayTra IS NULL
                        AND pm.HanTra < CURDATE()
                    THEN 1
                END
            ) AS SoCuonQuaHan,

            CASE

                WHEN COUNT(ct.MaChiTiet) = 0
                THEN 'ChuaCoChiTiet'

                WHEN COUNT(
                    CASE
                        WHEN ct.MaChiTiet IS NOT NULL
                            AND ct.NgayTra IS NULL
                        THEN 1
                    END
                ) = 0
                THEN 'DaTra'

                WHEN pm.HanTra < CURDATE()
                THEN 'QuaHan'

                ELSE 'DangMuon'

            END AS TrangThaiPhieu

        FROM PHIEUMUON pm

        INNER JOIN DOCGIA dg
            ON pm.MaDocGia = dg.MaDocGia

        LEFT JOIN CHITIETMUON ct
            ON pm.MaPhieu = ct.MaPhieu

        WHERE pm.MaNhanVien = %s

        GROUP BY
            pm.MaPhieu,
            pm.MaDocGia,
            dg.HoTen,
            pm.NgayMuon,
            pm.HanTra

        ORDER BY
            pm.NgayMuon DESC,
            pm.MaPhieu DESC

    """, (ma_nhan_vien,))

    return cursor.fetchall()


# ==================================================
# 12. ROUTE DANH SACH NHAN VIEN
# ==================================================

@nhanvien_bp.route("/", methods=["GET"])
def index():

    connection = None
    cursor = None

    filters = get_filters()

    page = filters["page"]

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        # Thong ke toan bo nhan vien
        stats = get_employee_stats(cursor)

        # Tao dieu kien tim kiem va bo loc
        where_clause, params = (
            build_where_clause(filters)
        )

        # Dem tong so ket qua sau khi loc
        total = count_employees(
            cursor,
            where_clause,
            params
        )

        # Tinh tong so trang
        total_pages = max(
            1,
            (total + PER_PAGE - 1) // PER_PAGE
        )

        # Khong cho vuot qua trang cuoi
        page = min(page, total_pages)

        offset = (page - 1) * PER_PAGE

        # Lay du lieu trang hien tai
        employees = get_employees(
            cursor,
            where_clause,
            params,
            PER_PAGE,
            offset
        )

        return render_template(
            "nhanvien/index.html",

            employees=employees,
            stats=stats,

            q=filters["q"],
            gioitinh=filters["gioitinh"],
            vaitro=filters["vaitro"],
            trangthai=filters["trangthai"],

            page=page,
            per_page=PER_PAGE,
            total=total,
            total_pages=total_pages,

            error_message=None,
            active_menu="nhan-vien"
        )

    except mysql.connector.Error as error:

        current_app.logger.error(
            "Loi truy van danh sach nhan vien. "
            "MySQL errno: %s",
            error.errno
        )

        return render_template(
            "nhanvien/index.html",

            employees=[],
            stats=None,

            q=filters["q"],
            gioitinh=filters["gioitinh"],
            vaitro=filters["vaitro"],
            trangthai=filters["trangthai"],

            page=1,
            per_page=PER_PAGE,
            total=0,
            total_pages=1,

            error_message=(
                "Không thể tải dữ liệu nhân viên. "
                "Vui lòng thử lại sau."
            ),

            active_menu="nhan-vien"

        ), 503

    finally:

        close_db(cursor, connection)


# ==================================================
# 13. ROUTE CHI TIET NHAN VIEN
# ==================================================

@nhanvien_bp.route(
    "/detail/<ma_nhan_vien>",
    methods=["GET"]
)
def detail(ma_nhan_vien):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        # Lay thong tin nhan vien va tai khoan
        employee = get_employee_by_id(
            cursor,
            ma_nhan_vien
        )

        # Nhan vien khong ton tai
        if employee is None:
            abort(404)

        # Thong ke nghiep vu
        loan_stats = get_employee_loan_stats(
            cursor,
            ma_nhan_vien
        )

        # Lich su lap phieu muon
        loan_history = get_employee_loan_history(
            cursor,
            ma_nhan_vien
        )

        # Kiem tra tai khoan
        has_account = (
            employee["MaTaiKhoan"] is not None
        )

        is_admin_account = (
            employee["VaiTro"] == "ADMIN"
        )

        # Kiem tra lich su nghiep vu
        has_loan_history = (
            loan_stats["TongPhieuMuon"] > 0
        )

        # Chi la dieu kien hien thi giao dien
        can_delete = (
            not is_admin_account
            and not has_loan_history
        )

        return render_template(
            "nhanvien/detail.html",

            employee=employee,
            loan_stats=loan_stats,
            loan_history=loan_history,

            has_account=has_account,
            is_admin_account=is_admin_account,
            has_loan_history=has_loan_history,
            can_delete=can_delete,

            error_message=None,
            active_menu="nhan-vien"
        )

    except mysql.connector.Error as error:

        current_app.logger.error(
            "Loi truy van chi tiet nhan vien. "
            "MySQL errno: %s",
            error.errno
        )

        return render_template(
            "nhanvien/detail.html",

            employee=None,
            loan_stats=None,
            loan_history=[],

            has_account=False,
            is_admin_account=False,
            has_loan_history=False,
            can_delete=False,

            error_message=(
                "Không thể tải thông tin nhân viên. "
                "Vui lòng thử lại sau."
            ),

            active_menu="nhan-vien"

        ), 503

    finally:

        close_db(cursor, connection)


class AccountStatusError(Exception):
    """Lỗi nghiệp vụ khi thay đổi trạng thái tài khoản."""


def update_account_status_transaction(
    ma_nhan_vien,
    trang_thai_moi,
    current_account_id
):

    ma_nhan_vien = str(
        ma_nhan_vien or ""
    ).strip().upper()

    if not ma_nhan_vien or len(ma_nhan_vien) > 10:
        raise AccountStatusError(
            "Mã nhân viên không hợp lệ."
        )

    if trang_thai_moi not in ("HoatDong", "BiKhoa"):
        raise AccountStatusError(
            "Trạng thái tài khoản không hợp lệ."
        )

    if not current_account_id:
        raise AccountStatusError(
            "Không xác định được tài khoản đang sử dụng."
        )

    connection = None
    cursor = None

    try:

        connection = get_db_connection()
        connection.start_transaction()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute("""
            SELECT MaNhanVien, HoTen
            FROM NHANVIEN
            WHERE MaNhanVien = %s
            FOR UPDATE
        """, (ma_nhan_vien,))

        employee = cursor.fetchone()

        if employee is None:
            raise AccountStatusError(
                "Nhân viên không tồn tại."
            )

        cursor.execute("""
            SELECT
                MaTaiKhoan,
                MaNhanVien,
                TenDangNhap,
                VaiTro,
                TrangThai
            FROM TAIKHOAN
            WHERE MaNhanVien = %s
            FOR UPDATE
        """, (ma_nhan_vien,))

        account = cursor.fetchone()

        if account is None:
            raise AccountStatusError(
                "Nhân viên chưa có tài khoản."
            )

        if account["MaTaiKhoan"] == current_account_id:
            raise AccountStatusError(
                "Không thể thay đổi trạng thái "
                "tài khoản đang sử dụng."
            )

        if account["VaiTro"] != "STAFF":
            raise AccountStatusError(
                "Không được khóa hoặc mở khóa "
                "tài khoản ADMIN."
            )

        trang_thai_cu = account["TrangThai"]

        if trang_thai_cu == trang_thai_moi:
            connection.commit()

            return {
                "changed": False,
                "MaNhanVien": employee["MaNhanVien"],
                "HoTen": employee["HoTen"],
                "MaTaiKhoan": account["MaTaiKhoan"],
                "TenDangNhap": account["TenDangNhap"],
                "TrangThaiCu": trang_thai_cu,
                "TrangThaiMoi": trang_thai_moi
            }

        cursor.execute("""
            UPDATE TAIKHOAN
            SET TrangThai = %s
            WHERE MaTaiKhoan = %s
              AND VaiTro = 'STAFF'
              AND TrangThai = %s
        """, (
            trang_thai_moi,
            account["MaTaiKhoan"],
            trang_thai_cu
        ))

        if cursor.rowcount != 1:
            raise AccountStatusError(
                "Không thể cập nhật trạng thái tài khoản."
            )

        connection.commit()

        return {
            "changed": True,
            "MaNhanVien": employee["MaNhanVien"],
            "HoTen": employee["HoTen"],
            "MaTaiKhoan": account["MaTaiKhoan"],
            "TenDangNhap": account["TenDangNhap"],
            "TrangThaiCu": trang_thai_cu,
            "TrangThaiMoi": trang_thai_moi
        }

    except Exception:
        if connection is not None:
            connection.rollback()

        raise

    finally:
        close_db(cursor, connection)


def handle_account_status_change(
    ma_nhan_vien,
    trang_thai_moi
):

    current_user = g.get("current_user")

    if (
        not current_user
        or current_user.get("VaiTro") != "ADMIN"
    ):
        abort(403)

    try:

        result = update_account_status_transaction(
            ma_nhan_vien=ma_nhan_vien,
            trang_thai_moi=trang_thai_moi,
            current_account_id=current_user.get(
                "MaTaiKhoan"
            )
        )

        if result["changed"]:
            action = (
                "Khóa"
                if trang_thai_moi == "BiKhoa"
                else "Mở khóa"
            )

            flash(
                f'{action} tài khoản '
                f'{result["TenDangNhap"]} thành công.',
                "success"
            )

        else:
            message = (
                "Tài khoản đã bị khóa trước đó."
                if trang_thai_moi == "BiKhoa"
                else "Tài khoản đang hoạt động."
            )

            flash(message, "info")

    except AccountStatusError as error:
        flash(str(error), "warning")

    except mysql.connector.Error:
        current_app.logger.exception(
            "Lỗi MySQL khi thay đổi trạng thái "
            "tài khoản nhân viên."
        )

        flash(
            "Không thể cập nhật trạng thái tài khoản. "
            "Vui lòng thử lại.",
            "danger"
        )

    return redirect(
        url_for(
            "nhanvien.detail",
            ma_nhan_vien=ma_nhan_vien
        )
    )


@nhanvien_bp.route(
    "/<ma_nhan_vien>/khoa-tai-khoan",
    methods=["POST"]
)
def lock_account(ma_nhan_vien):
    return handle_account_status_change(
        ma_nhan_vien,
        "BiKhoa"
    )


@nhanvien_bp.route(
    "/<ma_nhan_vien>/mo-khoa-tai-khoan",
    methods=["POST"]
)
def unlock_account(ma_nhan_vien):
    return handle_account_status_change(
        ma_nhan_vien,
        "HoatDong"
    )




# ==================================================
# 14. KHOI TAO DU LIEU FORM THEM NHAN VIEN
# ==================================================

def get_empty_employee_form():

    return {
        "MaNhanVien": "",
        "HoTen": "",
        "NgaySinh": "",
        "GioiTinh": "",
        "SoDienThoai": "",
        "Email": "",
        "DiaChi": "",

        "MaTaiKhoan": "",
        "TenDangNhap": ""
    }


# ==================================================
# 15. DOC DU LIEU FORM THEM NHAN VIEN
# ==================================================

def get_employee_form_data():

    return {
        "MaNhanVien": request.form.get(
            "MaNhanVien", ""
        ).strip().upper(),

        "HoTen": request.form.get(
            "HoTen", ""
        ).strip(),

        "NgaySinh": request.form.get(
            "NgaySinh", ""
        ).strip(),

        "GioiTinh": request.form.get(
            "GioiTinh", ""
        ).strip(),

        "SoDienThoai": request.form.get(
            "SoDienThoai", ""
        ).strip(),

        "Email": request.form.get(
            "Email", ""
        ).strip().lower(),

        "DiaChi": request.form.get(
            "DiaChi", ""
        ).strip(),

        "MaTaiKhoan": request.form.get(
            "MaTaiKhoan", ""
        ).strip().upper(),

        "TenDangNhap": request.form.get(
            "TenDangNhap", ""
        ).strip().lower()
    }



# ==================================================
# 16. VALIDATION THEM NHAN VIEN VA TAI KHOAN
# ==================================================

def validate_employee_add(
    data,
    password,
    confirm_password
):

    errors = {}

    # ----------------------------------------------
    # 1. MA NHAN VIEN
    # ----------------------------------------------

    if not data["MaNhanVien"]:

        errors["MaNhanVien"] = (
            "Vui lòng nhập mã nhân viên."
        )

    elif not re.fullmatch(
        EMPLOYEE_CODE_PATTERN,
        data["MaNhanVien"]
    ):

        errors["MaNhanVien"] = (
            "Mã nhân viên phải có dạng NV "
            "theo sau bởi 3 đến 8 chữ số."
        )

    # ----------------------------------------------
    # 2. HO TEN
    # ----------------------------------------------

    if not data["HoTen"]:

        errors["HoTen"] = (
            "Vui lòng nhập họ tên nhân viên."
        )

    elif len(data["HoTen"]) > 100:

        errors["HoTen"] = (
            "Họ tên không được vượt quá 100 ký tự."
        )

    # ----------------------------------------------
    # 3. NGAY SINH
    # ----------------------------------------------

    if data["NgaySinh"]:

        try:

            birthday = date.fromisoformat(
                data["NgaySinh"]
            )

            if birthday.isoformat() != data["NgaySinh"]:

                errors["NgaySinh"] = (
                    "Ngày sinh phải có định dạng YYYY-MM-DD."
                )

            elif birthday > date.today():

                errors["NgaySinh"] = (
                    "Ngày sinh không được vượt quá "
                    "ngày hiện tại."
                )

            elif birthday.year < 1000:

                errors["NgaySinh"] = (
                    "Ngày sinh nằm ngoài phạm vi hỗ trợ."
                )

        except ValueError:

            errors["NgaySinh"] = (
                "Ngày sinh không hợp lệ."
            )

    # ----------------------------------------------
    # 4. GIOI TINH
    # ----------------------------------------------

    if (
        data["GioiTinh"]
        and data["GioiTinh"] not in GIOI_TINH_OPTIONS
    ):

        errors["GioiTinh"] = (
            "Giới tính không hợp lệ."
        )

    # ----------------------------------------------
    # 5. SO DIEN THOAI
    # ----------------------------------------------

    if data["SoDienThoai"]:

        if not re.fullmatch(
            PHONE_PATTERN,
            data["SoDienThoai"]
        ):

            errors["SoDienThoai"] = (
                "Số điện thoại phải gồm 10 chữ số "
                "và bắt đầu bằng số 0."
            )

    # ----------------------------------------------
    # 6. EMAIL
    # ----------------------------------------------

    if data["Email"]:

        if len(data["Email"]) > 100:

            errors["Email"] = (
                "Email không được vượt quá 100 ký tự."
            )

        elif not re.fullmatch(
            EMAIL_PATTERN,
            data["Email"]
        ):

            errors["Email"] = (
                "Email không đúng định dạng."
            )

    # ----------------------------------------------
    # 7. DIA CHI
    # ----------------------------------------------

    if len(data["DiaChi"]) > 255:

        errors["DiaChi"] = (
            "Địa chỉ không được vượt quá 255 ký tự."
        )

    # ----------------------------------------------
    # 8. MA TAI KHOAN
    # ----------------------------------------------

    if not data["MaTaiKhoan"]:

        errors["MaTaiKhoan"] = (
            "Vui lòng nhập mã tài khoản."
        )

    elif not re.fullmatch(
        ACCOUNT_CODE_PATTERN,
        data["MaTaiKhoan"]
    ):

        errors["MaTaiKhoan"] = (
            "Mã tài khoản phải có dạng TK "
            "theo sau bởi 3 đến 8 chữ số."
        )

    # ----------------------------------------------
    # 9. TEN DANG NHAP
    # ----------------------------------------------

    username = data["TenDangNhap"]

    if not username:

        errors["TenDangNhap"] = (
            "Vui lòng nhập tên đăng nhập."
        )

    elif not (
        MIN_USERNAME_LENGTH
        <= len(username)
        <= MAX_USERNAME_LENGTH
    ):

        errors["TenDangNhap"] = (
            "Tên đăng nhập phải có từ 4 đến 50 ký tự."
        )

    elif not re.fullmatch(
        USERNAME_PATTERN,
        username
    ):

        errors["TenDangNhap"] = (
            "Tên đăng nhập chỉ được chứa chữ cái "
            "không dấu, chữ số, dấu chấm, "
            "gạch dưới hoặc gạch ngang."
        )

    # ----------------------------------------------
    # 10. MAT KHAU
    # ----------------------------------------------

    if not password or not password.strip():

        errors["MatKhau"] = (
            "Vui lòng nhập mật khẩu."
        )

    elif len(password) < MIN_PASSWORD_LENGTH:

        errors["MatKhau"] = (
            f"Mật khẩu phải có ít nhất "
            f"{MIN_PASSWORD_LENGTH} ký tự."
        )

    elif len(password) > MAX_PASSWORD_LENGTH:

        errors["MatKhau"] = (
            f"Mật khẩu không được vượt quá "
            f"{MAX_PASSWORD_LENGTH} ký tự."
        )

    # ----------------------------------------------
    # 11. XAC NHAN MAT KHAU
    # ----------------------------------------------

    if not confirm_password:

        errors["XacNhanMatKhau"] = (
            "Vui lòng xác nhận mật khẩu."
        )

    elif password != confirm_password:

        errors["XacNhanMatKhau"] = (
            "Mật khẩu xác nhận không trùng khớp."
        )

    return errors



# ==================================================
# 17. KIEM TRA TRUNG LAP DU LIEU
# ==================================================

def check_employee_add_duplicates(
    cursor,
    data
):

    errors = {}

    # ----------------------------------------------
    # 1. KIEM TRA MA NHAN VIEN
    # ----------------------------------------------

    cursor.execute("""
        SELECT EXISTS (
            SELECT 1
            FROM NHANVIEN
            WHERE MaNhanVien = %s
        ) AS IsExists
    """, (data["MaNhanVien"],))

    if cursor.fetchone()["IsExists"]:

        errors["MaNhanVien"] = (
            "Mã nhân viên đã tồn tại."
        )

    # ----------------------------------------------
    # 2. KIEM TRA EMAIL
    # ----------------------------------------------

    if data["Email"]:

        cursor.execute("""
            SELECT EXISTS (
                SELECT 1
                FROM NHANVIEN
                WHERE Email = %s
            ) AS IsExists
        """, (data["Email"],))

        if cursor.fetchone()["IsExists"]:

            errors["Email"] = (
                "Email đã được sử dụng."
            )

    # ----------------------------------------------
    # 3. KIEM TRA MA TAI KHOAN
    # ----------------------------------------------

    cursor.execute("""
        SELECT EXISTS (
            SELECT 1
            FROM TAIKHOAN
            WHERE MaTaiKhoan = %s
        ) AS IsExists
    """, (data["MaTaiKhoan"],))

    if cursor.fetchone()["IsExists"]:

        errors["MaTaiKhoan"] = (
            "Mã tài khoản đã tồn tại."
        )

    # ----------------------------------------------
    # 4. KIEM TRA TEN DANG NHAP
    # ----------------------------------------------

    cursor.execute("""
        SELECT EXISTS (
            SELECT 1
            FROM TAIKHOAN
            WHERE TenDangNhap = %s
        ) AS IsExists
    """, (data["TenDangNhap"],))

    if cursor.fetchone()["IsExists"]:

        errors["TenDangNhap"] = (
            "Tên đăng nhập đã được sử dụng."
        )

    return errors


# ==================================================
# 18. INSERT NHAN VIEN
# ==================================================

def insert_employee(cursor, data):

    birthday = (
        date.fromisoformat(data["NgaySinh"])
        if data["NgaySinh"]
        else None
    )

    cursor.execute("""
        INSERT INTO NHANVIEN (
            MaNhanVien,
            HoTen,
            NgaySinh,
            GioiTinh,
            SoDienThoai,
            Email,
            DiaChi
        )

        VALUES (
            %s, %s, %s, %s, %s, %s, %s
        )

    """, (
        data["MaNhanVien"],
        data["HoTen"],
        birthday,
        data["GioiTinh"] or None,
        data["SoDienThoai"] or None,
        data["Email"] or None,
        data["DiaChi"] or None
    ))

# ==================================================
# 19. INSERT TAI KHOAN STAFF
# ==================================================

def insert_staff_account(
    cursor,
    data,
    password_hash
):

    cursor.execute("""
        INSERT INTO TAIKHOAN (
            MaTaiKhoan,
            MaNhanVien,
            TenDangNhap,
            MatKhauHash,
            VaiTro,
            TrangThai
        )

        VALUES (
            %s, %s, %s, %s, 'STAFF', 'HoatDong'
        )

    """, (
        data["MaTaiKhoan"],
        data["MaNhanVien"],
        data["TenDangNhap"],
        password_hash
    ))



# ==================================================
# 20. TRANSACTION THEM NHAN VIEN VA TAI KHOAN
# ==================================================

def create_employee_with_account(
    data,
    password_hash
):

    connection = None
    cursor = None

    try:

        # 1. Mo ket noi database moi
        connection = get_db_connection()

        # 2. Bat dau Transaction
        connection.start_transaction()

        cursor = connection.cursor(
            dictionary=True
        )

        # 3. Kiem tra du lieu trung lap
        errors = check_employee_add_duplicates(
            cursor,
            data
        )

        if errors:

            connection.rollback()

            return errors

        # 4. Them nhan vien
        insert_employee(
            cursor,
            data
        )

        # 5. Them tai khoan STAFF
        insert_staff_account(
            cursor,
            data,
            password_hash
        )

        # 6. Luu ca hai ban ghi
        connection.commit()

        return {}

    except Exception:

        # Neu co bat ky loi nao truoc COMMIT,
        # huy cac thay doi trong Transaction.
        if connection is not None:

            try:

                connection.rollback()

            except mysql.connector.Error as rollback_error:

                current_app.logger.error(
                    "Khong the xac nhan ROLLBACK. "
                    "MySQL errno: %s",
                    rollback_error.errno
                )

        # Nem lai loi de Route xu ly
        raise

    finally:

        close_db(cursor, connection)


# ==================================================
# 21. HIEN THI FORM THEM NHAN VIEN
# ==================================================

def render_employee_add_form(
    data,
    errors=None,
    status_code=200
):

    return render_template(
        "nhanvien/form.html",

        data=data,
        errors=errors or {},

        active_menu="nhan-vien"

    ), status_code


# ==================================================
# 22. ROUTE THEM NHAN VIEN VA CAP TAI KHOAN
# ==================================================

@nhanvien_bp.route(
    "/add",
    methods=["GET", "POST"]
)
def add():

    # ----------------------------------------------
    # 1. HIEN THI FORM KHI NHAN GET
    # ----------------------------------------------

    if request.method == "GET":

        return render_employee_add_form(
            data=get_empty_employee_form()
        )

    # ----------------------------------------------
    # 2. DOC DU LIEU KHI NHAN POST
    # ----------------------------------------------

    data = get_employee_form_data()

    password = request.form.get(
        "MatKhau", ""
    )

    confirm_password = request.form.get(
        "XacNhanMatKhau", ""
    )

    # ----------------------------------------------
    # 3. VALIDATION
    # ----------------------------------------------

    errors = validate_employee_add(
        data,
        password,
        confirm_password
    )

    if errors:

        flash(
            "Vui lòng kiểm tra lại thông tin đã nhập.",
            "warning"
        )

        return render_employee_add_form(
            data=data,
            errors=errors,
            status_code=400
        )

    try:

        # ------------------------------------------
        # 4. BAM MAT KHAU
        # ------------------------------------------

        password_hash = generate_password_hash(
            password,
            method="scrypt"
        )

        if len(password_hash) > 255:

            raise ValueError(
                "Password hash exceeds column length."
            )

        # ------------------------------------------
        # 5. THUC HIEN TRANSACTION
        # ------------------------------------------

        errors = create_employee_with_account(
            data,
            password_hash
        )

        # ------------------------------------------
        # 6. DU LIEU BI TRUNG LAP
        # ------------------------------------------

        if errors:

            flash(
                "Thông tin nhân viên hoặc tài khoản "
                "đã tồn tại.",
                "warning"
            )

            return render_employee_add_form(
                data=data,
                errors=errors,
                status_code=409
            )

    # ----------------------------------------------
    # 7. XU LY LOI MYSQL
    # ----------------------------------------------

    except mysql.connector.Error as error:

        current_app.logger.error(
            "Loi them nhan vien va tai khoan. "
            "MySQL errno: %s",
            error.errno
        )

        # Loi PRIMARY KEY hoac UNIQUE
        if error.errno == 1062:

            flash(
                "Mã nhân viên, email, mã tài khoản "
                "hoặc tên đăng nhập đã tồn tại. "
                "Vui lòng kiểm tra lại.",
                "warning"
            )

            return render_employee_add_form(
                data=data,
                status_code=409
            )

        # Loi FOREIGN KEY
        if error.errno == 1452:

            flash(
                "Không thể tạo tài khoản do dữ liệu "
                "liên kết không hợp lệ.",
                "danger"
            )

            return render_employee_add_form(
                data=data,
                status_code=409
            )

        # Deadlock hoac Lock Wait Timeout
        if error.errno in (1205, 1213):

            flash(
                "Hệ thống đang xử lý giao dịch khác. "
                "Vui lòng thử lại.",
                "warning"
            )

            return render_employee_add_form(
                data=data,
                status_code=503
            )

        # Mat ket noi hoac loi ket noi
        if error.errno in (2002, 2003, 2006, 2013, 2055):

            flash(
                "Không thể xác nhận kết quả giao dịch. "
                "Vui lòng kiểm tra danh sách nhân viên "
                "trước khi thực hiện lại.",
                "danger"
            )

            return render_employee_add_form(
                data=data,
                status_code=503
            )

        # Cac loi MySQL khac
        flash(
            "Không thể hoàn tất thao tác thêm nhân viên. "
            "Vui lòng kiểm tra lại dữ liệu hoặc thử lại sau.",
            "danger"
        )

        return render_employee_add_form(
            data=data,
            status_code=500
        )

    # ----------------------------------------------
    # 8. XU LY LOI BAM MAT KHAU
    # ----------------------------------------------

    except (ValueError, RuntimeError):

        current_app.logger.error(
            "Khong the xu ly mat khau "
            "hoac hoan tat thao tac them nhan vien."
        )

        flash(
            "Không thể hoàn tất thao tác tạo tài khoản. "
            "Vui lòng liên hệ quản trị hệ thống.",
            "danger"
        )

        return render_employee_add_form(
            data=data,
            status_code=500
        )

    # ----------------------------------------------
    # 9. THEM THANH CONG
    # ----------------------------------------------

    flash(
        f"Đã thêm nhân viên {data['HoTen']} "
        "và cấp tài khoản STAFF thành công.",
        "success"
    )

    return redirect(
        url_for(
            "nhanvien.detail",
            ma_nhan_vien=data["MaNhanVien"]
        ),
        code=303
    )


# ==================================================
# 23. TRUY VAN NHAN VIEN PHUC VU CHINH SUA
# ==================================================

def get_employee_for_edit(
    cursor,
    ma_nhan_vien,
    for_update=False
):

    sql = """
        SELECT
            MaNhanVien,
            HoTen,
            NgaySinh,
            GioiTinh,
            SoDienThoai,
            Email,
            DiaChi

        FROM NHANVIEN

        WHERE MaNhanVien = %s
    """

    if for_update:
        sql += " FOR UPDATE"

    cursor.execute(
        sql,
        (ma_nhan_vien,)
    )

    return cursor.fetchone()

# ==================================================
# 24. CHUYEN DU LIEU NHAN VIEN SANG FORM
# ==================================================

def employee_to_edit_form(employee):

    return {
        "MaNhanVien": employee["MaNhanVien"],

        "HoTen": employee["HoTen"],

        "NgaySinh": (
            employee["NgaySinh"].isoformat()
            if employee["NgaySinh"]
            else ""
        ),

        "GioiTinh": employee["GioiTinh"] or "",

        "SoDienThoai": (
            employee["SoDienThoai"] or ""
        ),

        "Email": employee["Email"] or "",

        "DiaChi": employee["DiaChi"] or ""
    }

# ==================================================
# 25. DOC DU LIEU FORM CHINH SUA NHAN VIEN
# ==================================================

def get_employee_edit_form_data(
    ma_nhan_vien
):

    return {
        "MaNhanVien": ma_nhan_vien,

        "HoTen": request.form.get(
            "HoTen", ""
        ).strip(),

        "NgaySinh": request.form.get(
            "NgaySinh", ""
        ).strip(),

        "GioiTinh": request.form.get(
            "GioiTinh", ""
        ).strip(),

        "SoDienThoai": request.form.get(
            "SoDienThoai", ""
        ).strip(),

        "Email": request.form.get(
            "Email", ""
        ).strip().lower(),

        "DiaChi": request.form.get(
            "DiaChi", ""
        ).strip()
    }


# ==================================================
# 26. VALIDATION CHINH SUA NHAN VIEN
# ==================================================

def validate_employee_edit(data):

    errors = {}

    # ----------------------------------------------
    # 1. HO TEN
    # ----------------------------------------------

    if not data["HoTen"]:

        errors["HoTen"] = (
            "Vui lòng nhập họ tên nhân viên."
        )

    elif len(data["HoTen"]) > 100:

        errors["HoTen"] = (
            "Họ tên không được vượt quá 100 ký tự."
        )

    # ----------------------------------------------
    # 2. NGAY SINH
    # ----------------------------------------------

    if data["NgaySinh"]:

        try:

            birthday = date.fromisoformat(
                data["NgaySinh"]
            )

            if birthday.isoformat() != data["NgaySinh"]:

                errors["NgaySinh"] = (
                    "Ngày sinh phải có định dạng YYYY-MM-DD."
                )

            elif birthday > date.today():

                errors["NgaySinh"] = (
                    "Ngày sinh không được vượt quá "
                    "ngày hiện tại."
                )

            elif birthday.year < 1000:

                errors["NgaySinh"] = (
                    "Ngày sinh nằm ngoài phạm vi hỗ trợ."
                )

        except ValueError:

            errors["NgaySinh"] = (
                "Ngày sinh không hợp lệ."
            )

    # ----------------------------------------------
    # 3. GIOI TINH
    # ----------------------------------------------

    if (
        data["GioiTinh"]
        and data["GioiTinh"] not in GIOI_TINH_OPTIONS
    ):

        errors["GioiTinh"] = (
            "Giới tính không hợp lệ."
        )

    # ----------------------------------------------
    # 4. SO DIEN THOAI
    # ----------------------------------------------

    if data["SoDienThoai"]:

        if not re.fullmatch(
            PHONE_PATTERN,
            data["SoDienThoai"]
        ):

            errors["SoDienThoai"] = (
                "Số điện thoại phải gồm 10 chữ số "
                "và bắt đầu bằng số 0."
            )

    # ----------------------------------------------
    # 5. EMAIL
    # ----------------------------------------------

    if data["Email"]:

        if len(data["Email"]) > 100:

            errors["Email"] = (
                "Email không được vượt quá 100 ký tự."
            )

        elif not re.fullmatch(
            EMAIL_PATTERN,
            data["Email"]
        ):

            errors["Email"] = (
                "Email không đúng định dạng."
            )

    # ----------------------------------------------
    # 6. DIA CHI
    # ----------------------------------------------

    if len(data["DiaChi"]) > 255:

        errors["DiaChi"] = (
            "Địa chỉ không được vượt quá 255 ký tự."
        )

    return errors

# ==================================================
# 27. KIEM TRA EMAIL TRUNG LAP KHI CHINH SUA
# ==================================================

def check_employee_edit_email_exists(
    cursor,
    email,
    ma_nhan_vien
):

    if not email:
        return False

    cursor.execute("""
        SELECT EXISTS (
            SELECT 1

            FROM NHANVIEN

            WHERE Email = %s
              AND MaNhanVien <> %s

        ) AS IsExists

    """, (
        email,
        ma_nhan_vien
    ))

    result = cursor.fetchone()

    return bool(result["IsExists"])

# ==================================================
# 28. UPDATE THONG TIN NHAN VIEN
# ==================================================

def update_employee(
    cursor,
    ma_nhan_vien,
    data
):

    birthday = (
        date.fromisoformat(data["NgaySinh"])
        if data["NgaySinh"]
        else None
    )

    cursor.execute("""
        UPDATE NHANVIEN

        SET
            HoTen = %s,
            NgaySinh = %s,
            GioiTinh = %s,
            SoDienThoai = %s,
            Email = %s,
            DiaChi = %s

        WHERE MaNhanVien = %s

    """, (
        data["HoTen"],
        birthday,
        data["GioiTinh"] or None,
        data["SoDienThoai"] or None,
        data["Email"] or None,
        data["DiaChi"] or None,
        ma_nhan_vien
    ))

    return cursor.rowcount


# ==================================================
# 29. TRANSACTION CHINH SUA NHAN VIEN
# ==================================================

def update_employee_transaction(
    ma_nhan_vien,
    data
):

    connection = None
    cursor = None

    try:

        # ------------------------------------------
        # 1. MO KET NOI DATABASE MOI
        # ------------------------------------------

        connection = get_db_connection()

        # ------------------------------------------
        # 2. BAT DAU TRANSACTION
        # ------------------------------------------

        connection.start_transaction()

        cursor = connection.cursor(
            dictionary=True
        )

        # ------------------------------------------
        # 3. KIEM TRA TON TAI VA KHOA NHAN VIEN
        # ------------------------------------------

        employee = get_employee_for_edit(
            cursor,
            ma_nhan_vien,
            for_update=True
        )

        if employee is None:

            connection.rollback()

            return {
                "status": "not_found",
                "errors": {}
            }

        # ------------------------------------------
        # 4. KIEM TRA EMAIL TRUNG LAP
        # ------------------------------------------

        email_exists = (
            check_employee_edit_email_exists(
                cursor,
                data["Email"],
                ma_nhan_vien
            )
        )

        if email_exists:

            connection.rollback()

            return {
                "status": "duplicate",
                "errors": {
                    "Email": (
                        "Email đã được sử dụng "
                        "bởi nhân viên khác."
                    )
                }
            }

        # ------------------------------------------
        # 5. UPDATE NHAN VIEN
        # ------------------------------------------

        affected_rows = update_employee(
            cursor,
            ma_nhan_vien,
            data
        )

        # ------------------------------------------
        # 6. COMMIT
        # ------------------------------------------

        connection.commit()

        return {
            "status": "success",
            "errors": {},
            "affected_rows": affected_rows
        }

    except Exception:

        # ------------------------------------------
        # 7. ROLLBACK KHI XAY RA LOI
        # ------------------------------------------

        if connection is not None:

            try:

                connection.rollback()

            except mysql.connector.Error as rollback_error:

                current_app.logger.error(
                    "Khong the xac nhan ROLLBACK "
                    "khi chinh sua nhan vien. "
                    "MySQL errno: %s",
                    rollback_error.errno
                )

        raise

    finally:

        # ------------------------------------------
        # 8. DONG KET NOI
        # ------------------------------------------

        close_db(cursor, connection)

# ==================================================
# 30. HIEN THI FORM CHINH SUA NHAN VIEN
# ==================================================

def render_employee_edit_form(
    data,
    errors=None,
    status_code=200
):

    return render_template(
        "nhanvien/edit.html",

        data=data,

        errors=errors or {},

        today=date.today().isoformat(),

        active_menu="nhan-vien"

    ), status_code


# ==================================================
# 31. ROUTE CHINH SUA THONG TIN NHAN VIEN
# ==================================================

@nhanvien_bp.route(
    "/edit/<ma_nhan_vien>",
    methods=["GET", "POST"]
)
def edit(ma_nhan_vien):

    # ----------------------------------------------
    # 1. XU LY HTTP GET
    # ----------------------------------------------

    if request.method == "GET":

        connection = None
        cursor = None

        try:

            connection = get_db_connection()

            cursor = connection.cursor(
                dictionary=True
            )

            employee = get_employee_for_edit(
                cursor,
                ma_nhan_vien
            )

            if employee is None:
                abort(404)

            data = employee_to_edit_form(
                employee
            )

            return render_employee_edit_form(
                data=data
            )

        except mysql.connector.Error as error:

            current_app.logger.error(
                "Loi truy van nhan vien de chinh sua. "
                "MySQL errno: %s",
                error.errno
            )

            abort(503)

        finally:

            close_db(cursor, connection)

    # ----------------------------------------------
    # 2. DOC DU LIEU HTTP POST
    # ----------------------------------------------

    data = get_employee_edit_form_data(
        ma_nhan_vien
    )

    # ----------------------------------------------
    # 3. VALIDATION
    # ----------------------------------------------

    errors = validate_employee_edit(
        data
    )

    if errors:

        flash(
            "Vui lòng kiểm tra lại thông tin đã nhập.",
            "warning"
        )

        return render_employee_edit_form(
            data=data,
            errors=errors,
            status_code=400
        )

    try:

        # ------------------------------------------
        # 4. THUC HIEN TRANSACTION
        # ------------------------------------------

        result = update_employee_transaction(
            ma_nhan_vien,
            data
        )

        # ------------------------------------------
        # 5. NHAN VIEN KHONG TON TAI
        # ------------------------------------------

        if result["status"] == "not_found":

            abort(404)

        # ------------------------------------------
        # 6. EMAIL BI TRUNG LAP
        # ------------------------------------------

        if result["status"] == "duplicate":

            flash(
                "Email đã được sử dụng "
                "bởi nhân viên khác.",
                "warning"
            )

            return render_employee_edit_form(
                data=data,
                errors=result["errors"],
                status_code=409
            )

    # ----------------------------------------------
    # 7. XU LY LOI MYSQL
    # ----------------------------------------------

    except mysql.connector.Error as error:

        current_app.logger.error(
            "Loi chinh sua nhan vien. "
            "MySQL errno: %s",
            error.errno
        )

        # Loi UNIQUE
        if error.errno == 1062:

            flash(
                "Thông tin cập nhật bị trùng lặp. "
                "Vui lòng kiểm tra lại email.",
                "warning"
            )

            return render_employee_edit_form(
                data=data,
                errors={
                    "Email": (
                        "Email có thể đã được "
                        "nhân viên khác sử dụng."
                    )
                },
                status_code=409
            )

        # Deadlock hoac Lock Wait Timeout
        if error.errno in (1205, 1213):

            flash(
                "Hệ thống đang xử lý giao dịch khác. "
                "Vui lòng thử lại.",
                "warning"
            )

            return render_employee_edit_form(
                data=data,
                status_code=503
            )

        # Loi ket noi database
        if error.errno in (
            2002, 2003, 2006, 2013, 2055
        ):

            flash(
                "Không thể xác nhận kết quả cập nhật. "
                "Vui lòng kiểm tra lại thông tin "
                "nhân viên trước khi thử lại.",
                "danger"
            )

            return render_employee_edit_form(
                data=data,
                status_code=503
            )

        # Cac loi MySQL khac
        flash(
            "Không thể cập nhật thông tin nhân viên. "
            "Vui lòng thử lại sau.",
            "danger"
        )

        return render_employee_edit_form(
            data=data,
            status_code=500
        )

    # ----------------------------------------------
    # 8. THONG BAO THANH CONG
    # ----------------------------------------------

    flash(
        "Đã lưu thông tin nhân viên thành công.",
        "success"
    )

    # ----------------------------------------------
    # 9. CHUYEN HUONG TRANG CHI TIET
    # ----------------------------------------------

    return redirect(
        url_for(
            "nhanvien.detail",
            ma_nhan_vien=ma_nhan_vien
        ),
        code=303
    )
