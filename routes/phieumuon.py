import json
import re
import secrets

from datetime import date, timedelta

from flask import (
    Blueprint,
    render_template,
    request,
    redirect,
    url_for,
    abort,
    flash,
    g,
    current_app
)

from mysql.connector import Error

from database import get_db_connection


# ==================================================
# BLUEPRINT
# ==================================================

phieumuon_bp = Blueprint(
    "phieumuon",
    __name__,
    url_prefix="/phieumuon"
)

# ==================================================
# CONSTANTS
# ==================================================

DEFAULT_PAGE = 1
DEFAULT_PER_PAGE = 10

ALLOWED_PER_PAGE = (10, 20, 50)

MAX_KEYWORD_LENGTH = 255

MAX_PAGE = 1_000_000


LOAN_STATUS_LABELS = {
    "DangMuon": "Đang mượn",
    "TraMotPhan": "Trả một phần",
    "DaTra": "Đã trả",
    "QuaHan": "Quá hạn",
    "ChuaCoChiTiet": "Chưa có chi tiết"
}


LOAN_STATUS_CLASSES = {
    "DangMuon": "primary",
    "TraMotPhan": "warning",
    "DaTra": "success",
    "QuaHan": "danger",
    "ChuaCoChiTiet": "secondary"
}


ALLOWED_PROCEDURES = {
    "SP_DanhSachPhieuMuon",
    "SP_ChiTietPhieuMuon",
    "SP_TaoPhieuMuon"
}

# ==================================================
# AUTHENTICATION & AUTHORIZATION
# ==================================================

@phieumuon_bp.before_request
def protect_phieumuon_routes():
    user = getattr(g, "current_user", None)

    if not user:
        abort(401)

    if user.get("TrangThai") != "HoatDong":
        abort(403)

    if user.get("VaiTro") not in ("ADMIN", "STAFF"):
        abort(403)


# ==================================================
# FILTER VALIDATION
# ==================================================

def parse_positive_int(
    raw_value,
    field_name,
    default_value,
    max_value
):
    if raw_value is None:
        return default_value

    raw_value = raw_value.strip()

    if not raw_value.isascii() or not raw_value.isdigit():
        raise ValueError(
            f"{field_name} phải là số nguyên dương."
        )

    # Tránh chuyển đổi chuỗi số quá lớn.
    if len(raw_value) > 10:
        raise ValueError(
            f"{field_name} vượt quá giới hạn cho phép."
        )

    value = int(raw_value)

    if value < 1 or value > max_value:
        raise ValueError(
            f"{field_name} phải nằm trong khoảng "
            f"1 đến {max_value}."
        )

    return value



def parse_optional_date(raw_value, field_name):
    if raw_value is None:
        return None

    raw_value = raw_value.strip()

    if not raw_value:
        return None

    try:
        parsed_date = date.fromisoformat(raw_value)

        if parsed_date.isoformat() != raw_value:
            raise ValueError

        if parsed_date.year < 1000:
            raise ValueError

        return parsed_date

    except ValueError:
        raise ValueError(
            f"{field_name} không hợp lệ. "
            "Vui lòng sử dụng định dạng YYYY-MM-DD."
        )



def normalize_loan_status(raw_status):
    raw_status = (raw_status or "").strip()

    if raw_status.upper() in ("", "ALL"):
        return ""

    status_mapping = {
        status.upper(): status
        for status in LOAN_STATUS_LABELS
    }

    normalized_status = status_mapping.get(
        raw_status.upper()
    )

    if normalized_status is None:
        raise ValueError(
            "Trạng thái phiếu mượn không hợp lệ."
        )

    return normalized_status



def parse_list_filters(args):
    keyword = args.get("q", "").strip()

    if len(keyword) > MAX_KEYWORD_LENGTH:
        raise ValueError(
            "Từ khóa tìm kiếm không được vượt quá "
            f"{MAX_KEYWORD_LENGTH} ký tự."
        )

    status = normalize_loan_status(
        args.get("trang_thai")
    )

    from_date = parse_optional_date(
        args.get("tu_ngay"),
        "Từ ngày"
    )

    to_date = parse_optional_date(
        args.get("den_ngay"),
        "Đến ngày"
    )

    if (
        from_date is not None
        and to_date is not None
        and from_date > to_date
    ):
        raise ValueError(
            "Từ ngày không được lớn hơn đến ngày."
        )

    page = parse_positive_int(
        args.get("page"),
        "Trang",
        DEFAULT_PAGE,
        MAX_PAGE
    )

    per_page = parse_positive_int(
        args.get("per_page"),
        "Số bản ghi mỗi trang",
        DEFAULT_PER_PAGE,
        max(ALLOWED_PER_PAGE)
    )

    if per_page not in ALLOWED_PER_PAGE:
        raise ValueError(
            "Số bản ghi mỗi trang chỉ được "
            "nhận giá trị 10, 20 hoặc 50."
        )

    return {
        "q": keyword,
        "trang_thai": status,
        "tu_ngay": from_date,
        "den_ngay": to_date,
        "page": page,
        "per_page": per_page
    }



def build_filter_query_params(filters):
    return {
        "q": filters["q"],
        "trang_thai": filters["trang_thai"],
        "tu_ngay": (
            filters["tu_ngay"].isoformat()
            if filters["tu_ngay"]
            else ""
        ),
        "den_ngay": (
            filters["den_ngay"].isoformat()
            if filters["den_ngay"]
            else ""
        ),
        "page": filters["page"],
        "per_page": filters["per_page"]
    }



# ==================================================
# STORED PROCEDURE HELPER
# ==================================================

def call_stored_procedure(
    cursor,
    procedure_name,
    args=()
):
    if procedure_name not in ALLOWED_PROCEDURES:
        raise ValueError(
            "Stored Procedure không được phép gọi."
        )

    cursor.callproc(
        procedure_name,
        args
    )

    result_sets = []

    for result in cursor.stored_results():
        try:
            rows = result.fetchall()

            columns = [
                column[0]
                for column in result.description
            ]

            normalized_rows = []

            for row in rows:
                if isinstance(row, dict):
                    normalized_rows.append(row)
                else:
                    normalized_rows.append(
                        dict(zip(columns, row))
                    )

            result_sets.append(normalized_rows)

        finally:
            result.close()

    return result_sets



def validate_loan_list_result(result_sets):
    if len(result_sets) != 2:
        raise RuntimeError(
            "SP_DanhSachPhieuMuon phải trả về "
            "đúng 2 Result Set."
        )

    pagination_rows = result_sets[0]
    loan_rows = result_sets[1]

    if len(pagination_rows) != 1:
        raise RuntimeError(
            "Result Set phân trang không hợp lệ."
        )

    required_pagination_fields = {
        "TongSoBanGhi",
        "TongSoTrang",
        "TrangHienTai",
        "KichThuocTrang"
    }

    required_loan_fields = {
        "MaPhieu",
        "MaDocGia",
        "TenDocGia",
        "MaNhanVien",
        "TenNhanVien",
        "NgayMuon",
        "HanTra",
        "TongSoCuon",
        "SoCuonDaTra",
        "SoCuonChuaTra",
        "SoCuonQuaHan",
        "TrangThaiPhieu"
    }

    pagination = pagination_rows[0]

    if not required_pagination_fields.issubset(
        pagination.keys()
    ):
        raise RuntimeError(
            "Thiếu trường dữ liệu phân trang."
        )

    for loan in loan_rows:
        if not required_loan_fields.issubset(
            loan.keys()
        ):
            raise RuntimeError(
                "Thiếu trường dữ liệu phiếu mượn."
            )

    return pagination, loan_rows



# ==================================================
# LOAN STATISTICS
# ==================================================

def get_loan_statistics(cursor):
    sql = """
        SELECT
            FN_TrangThaiPhieuMuon(MaPhieu)
                AS TrangThaiPhieu,

            COUNT(*) AS SoLuong

        FROM PHIEUMUON

        GROUP BY TrangThaiPhieu
    """

    cursor.execute(sql)

    rows = cursor.fetchall()

    stats = {
        "TongSoPhieu": 0,
        "SoPhieuDangMuon": 0,
        "SoPhieuTraMotPhan": 0,
        "SoPhieuDaTra": 0,
        "SoPhieuQuaHan": 0,
        "SoPhieuChuaCoChiTiet": 0,
        "SoPhieuKhac": 0,
        "SoPhieuChuaHoanTat": 0
    }

    status_mapping = {
        "DangMuon": "SoPhieuDangMuon",
        "TraMotPhan": "SoPhieuTraMotPhan",
        "DaTra": "SoPhieuDaTra",
        "QuaHan": "SoPhieuQuaHan",
        "ChuaCoChiTiet": "SoPhieuChuaCoChiTiet"
    }

    for row in rows:
        status = row["TrangThaiPhieu"]
        quantity = int(row["SoLuong"])

        stats["TongSoPhieu"] += quantity

        target_key = status_mapping.get(
            status,
            "SoPhieuKhac"
        )

        stats[target_key] += quantity

    stats["SoPhieuChuaHoanTat"] = (
        stats["SoPhieuDangMuon"]
        + stats["SoPhieuTraMotPhan"]
        + stats["SoPhieuQuaHan"]
    )

    return stats


# ==================================================
# PAGINATION
# ==================================================

def build_pagination(raw_pagination):
    total = int(
        raw_pagination["TongSoBanGhi"]
    )

    total_pages = int(
        raw_pagination["TongSoTrang"]
    )

    page = int(
        raw_pagination["TrangHienTai"]
    )

    per_page = int(
        raw_pagination["KichThuocTrang"]
    )

    expected_pages = (
        (total + per_page - 1) // per_page
        if per_page > 0
        else -1
    )

    if (
        total < 0
        or total_pages < 0
        or page < 1
        or per_page not in ALLOWED_PER_PAGE
        or total_pages != expected_pages
    ):
        raise RuntimeError(
            "Thông tin phân trang từ Database "
            "không hợp lệ."
        )

    has_prev = total_pages > 0 and page > 1
    has_next = page < total_pages

    if total == 0 or page > total_pages:
        start_item = 0
        end_item = 0
    else:
        start_item = (page - 1) * per_page + 1
        end_item = min(page * per_page, total)

    return {
        "page": page,
        "per_page": per_page,
        "total": total,
        "total_pages": total_pages,

        "has_prev": has_prev,
        "has_next": has_next,

        "prev_page": page - 1 if has_prev else None,
        "next_page": page + 1 if has_next else None,

        "start_item": start_item,
        "end_item": end_item
    }


def build_page_numbers(
    current_page,
    total_pages,
    radius=2
):
    """
    Tạo danh sách số trang hiển thị.

    None đại diện cho dấu ba chấm.
    """

    if total_pages <= 1:
        return []

    current_page = max(
        1,
        min(current_page, total_pages)
    )

    pages = {1, total_pages}

    start = max(
        1,
        current_page - radius
    )

    end = min(
        total_pages,
        current_page + radius
    )

    pages.update(
        range(start, end + 1)
    )

    sorted_pages = sorted(pages)

    result = []
    previous = None

    for page in sorted_pages:

        if previous is not None:

            gap = page - previous

            if gap == 2:
                result.append(previous + 1)

            elif gap > 2:
                result.append(None)

        result.append(page)

        previous = page

    return result



# ==================================================
# DATABASE QUERIES
# ==================================================

def get_loan_list(filters):
    connection = None
    cursor = None

    try:
        connection = get_db_connection()

        if connection is None:
            raise RuntimeError(
                "Không thể khởi tạo kết nối Database."
            )

        # Đảm bảo danh sách, tổng số bản ghi và
        # thống kê sử dụng cùng snapshot dữ liệu.
        connection.start_transaction(
            isolation_level="REPEATABLE READ",
            readonly=True,
            consistent_snapshot=True
        )

        cursor = connection.cursor(
            dictionary=True,
            buffered=True
        )

        procedure_args = (
            filters["q"],
            filters["trang_thai"],
            filters["tu_ngay"],
            filters["den_ngay"],
            filters["page"],
            filters["per_page"]
        )

        result_sets = call_stored_procedure(
            cursor,
            "SP_DanhSachPhieuMuon",
            procedure_args
        )

        raw_pagination, loan_list = (
            validate_loan_list_result(result_sets)
        )

        pagination = build_pagination(
            raw_pagination
        )

        if (
            pagination["page"] != filters["page"]
            or pagination["per_page"] != filters["per_page"]
        ):
            raise RuntimeError(
                "Thông tin phân trang không khớp yêu cầu."
            )

        expected_rows = max(
            0,
            pagination["end_item"]
            - pagination["start_item"] + 1
        ) if pagination["start_item"] else 0

        if len(loan_list) != expected_rows:
            raise RuntimeError(
                "Số lượng phiếu trả về không khớp "
                "thông tin phân trang."
            )

        stats = get_loan_statistics(cursor)

        connection.commit()

        return loan_list, pagination, stats

    except Exception:
        if connection is not None:
            try:
                connection.rollback()
            except Error:
                current_app.logger.exception(
                    "Không thể rollback giao dịch đọc."
                )

        raise

    finally:
        if cursor is not None:
            try:
                cursor.close()
            except Error:
                current_app.logger.exception(
                    "Không thể đóng Cursor."
                )

        if connection is not None:
            try:
                connection.close()
            except Error:
                current_app.logger.exception(
                    "Không thể đóng Connection."
                )



# ==================================================
# ROUTES
# ==================================================

@phieumuon_bp.route("/", methods=["GET"])
def index():
    # Bước 1: Validation Query Parameters.
    try:
        filters = parse_list_filters(
            request.args
        )

    except ValueError as exc:
        abort(
            400,
            description=str(exc)
        )

    # Bước 2: Truy xuất dữ liệu.
    try:
        loan_list, pagination, stats = (
            get_loan_list(filters)
        )

    except Error as exc:
        current_app.logger.exception(
            "Lỗi MySQL khi tải danh sách phiếu mượn."
        )

        if exc.errno in (
            1040,
            1042,
            1053,
            1205,
            1213,
            2002,
            2003,
            2006,
            2013
        ):
            abort(
                503,
                description=(
                    "Database đang tạm thời không khả dụng. "
                    "Vui lòng thử lại sau."
                )
            )

        abort(
            500,
            description=(
                "Không thể tải danh sách phiếu mượn."
            )
        )

    except Exception:
        current_app.logger.exception(
            "Lỗi xử lý danh sách phiếu mượn."
        )

        abort(
            500,
            description=(
                "Đã xảy ra lỗi khi xử lý dữ liệu."
            )
        )

    # Bước 3: Xử lý trang vượt giới hạn.
    last_valid_page = max(
        1,
        pagination["total_pages"]
    )

    if filters["page"] > last_valid_page:
        query_params = build_filter_query_params(
            filters
        )

        query_params["page"] = last_valid_page

        return redirect(
            url_for(
                "phieumuon.index",
                **query_params
            )
        )

    # Bước 4: Chuẩn hóa bộ lọc cho Template.
    template_filters = build_filter_query_params(
        filters
    )

    def page_url(target_page):
        params = dict(template_filters)
        params["page"] = target_page
        return url_for("phieumuon.index", **params)

    # Bước 5: Render giao diện.
    return render_template(
        "phieumuon/index.html",

        phieu_muon_list=loan_list,
        pagination=pagination,
        filters=template_filters,
        stats=stats,

        status_labels=LOAN_STATUS_LABELS,
        status_classes=LOAN_STATUS_CLASSES,
        per_page_options=ALLOWED_PER_PAGE,

        page_url=page_url
    )




# ==================================================
# CHI TIẾT PHIẾU MƯỢN
# ==================================================

DETAIL_STATUS_LABELS = {
    "DangMuon": "Đang mượn",
    "QuaHan": "Quá hạn",
    "DaTra": "Đã trả",
    "DaTraTre": "Đã trả trễ"
}


DETAIL_STATUS_CLASSES = {
    "DangMuon": "primary",
    "QuaHan": "danger",
    "DaTra": "success",
    "DaTraTre": "warning"
}


BOOK_CONDITION_LABELS = {
    "Tot": "Tốt",
    "HuHong": "Hư hỏng",
    "Mat": "Mất"
}


def get_loan_detail(ma_phieu):
    """
    Lấy thông tin chi tiết phiếu mượn.

    Result Set 1: Thông tin phiếu.
    Result Set 2: Danh sách cuốn sách.
    """

    conn = None
    cursor = None

    try:
        conn = get_db_connection()

        conn.start_transaction(
            isolation_level="REPEATABLE READ",
            readonly=True,
            consistent_snapshot=True
        )

        cursor = conn.cursor(dictionary=True)

        result_sets = call_stored_procedure(
            cursor,
            "SP_ChiTietPhieuMuon",
            (ma_phieu,)
        )

        if len(result_sets) != 2:
            raise RuntimeError(
                "SP_ChiTietPhieuMuon phải trả về 2 Result Set."
            )

        header_rows = result_sets[0]
        detail_rows = result_sets[1]

        if len(header_rows) != 1:
            raise RuntimeError(
                "Thông tin phiếu mượn không hợp lệ."
            )

        loan = header_rows[0]

        conn.commit()

        return loan, detail_rows

    except Exception:

        if conn is not None and conn.in_transaction:
            conn.rollback()

        raise

    finally:

        if cursor is not None:
            cursor.close()

        if conn is not None:
            conn.close()


# ==================================================
# ROUTE CHI TIẾT PHIẾU MƯỢN
# ==================================================

@phieumuon_bp.route(
    "/<ma_phieu>",
    methods=["GET"]
)
def detail(ma_phieu):

    ma_phieu = ma_phieu.strip().upper()

    # Kiểm tra mã phiếu.
    if not ma_phieu or len(ma_phieu) > 10:
        abort(400)

    try:

        loan, loan_details = get_loan_detail(
            ma_phieu
        )

    except Error as exc:

        # Stored Procedure báo phiếu không tồn tại.
        if (
            exc.sqlstate == "45000"
            and "CTPM02" in str(exc)
        ):
            abort(404)

        current_app.logger.exception(
            "Lỗi lấy chi tiết phiếu mượn %s",
            ma_phieu
        )

        abort(500)

    except Exception:

        current_app.logger.exception(
            "Lỗi xử lý chi tiết phiếu mượn %s",
            ma_phieu
        )

        abort(500)

    # Tính tỷ lệ phục vụ hiển thị.
    total_books = loan["TongSoCuon"]
    returned_books = loan["SoCuonDaTra"]

    progress = (
        round(returned_books * 100 / total_books)
        if total_books > 0
        else 0
    )

    return render_template(
        "phieumuon/detail.html",

        loan=loan,
        loan_details=loan_details,
        progress=progress,

        status_labels=LOAN_STATUS_LABELS,
        status_classes=LOAN_STATUS_CLASSES,

        detail_status_labels=DETAIL_STATUS_LABELS,
        detail_status_classes=DETAIL_STATUS_CLASSES,

        condition_labels=BOOK_CONDITION_LABELS
    )


# ==================================================
# LẬP PHIẾU MƯỢN - HÀM HỖ TRỢ
# ==================================================

class LoanCreationError(Exception):
    pass


def generate_loan_code(prefix):
    return prefix + secrets.token_hex(4).upper()


def normalize_loan_code(value):
    return str(value or "").strip().upper()


def get_loan_form_data():
    connection = None
    cursor = None

    try:
        connection = get_db_connection()

        if connection is None:
            raise RuntimeError(
                "Không thể khởi tạo kết nối Database."
            )

        connection.start_transaction(
            isolation_level="REPEATABLE READ",
            readonly=True,
            consistent_snapshot=True
        )

        cursor = connection.cursor(
            dictionary=True,
            buffered=True
        )

        cursor.execute("""
            SELECT CURDATE() AS Today
        """)

        today_row = cursor.fetchone()

        if not today_row or today_row["Today"] is None:
            raise RuntimeError(
                "Không lấy được ngày hiện tại từ Database."
            )

        cursor.execute("""
            SELECT
                dg.MaDocGia,
                dg.HoTen,
                dg.SoDienThoai,
                FN_SoSachDangMuon(
                    dg.MaDocGia
                ) AS SoSachDangMuon,
                FN_SoSachQuaHan(
                    dg.MaDocGia
                ) AS SoSachQuaHan
            FROM DOCGIA AS dg
            ORDER BY dg.HoTen, dg.MaDocGia
        """)

        readers = cursor.fetchall()

        cursor.execute("""
            SELECT
                MaCuonSach,
                MaSach,
                TenSach,
                TenTheLoai
            FROM VW_SachCoSan
            ORDER BY TenSach, MaCuonSach
        """)

        available_books = cursor.fetchall()

        connection.commit()

        return {
            "today": today_row["Today"],
            "readers": readers,
            "available_books": available_books
        }

    except Exception:
        if connection is not None and connection.in_transaction:
            try:
                connection.rollback()
            except Error:
                current_app.logger.exception(
                    "Không thể rollback khi tải form lập phiếu."
                )

        raise

    finally:
        if cursor is not None:
            try:
                cursor.close()
            except Error:
                current_app.logger.exception(
                    "Không thể đóng Cursor form lập phiếu."
                )

        if connection is not None:
            try:
                connection.close()
            except Error:
                current_app.logger.exception(
                    "Không thể đóng Connection form lập phiếu."
                )


def validate_create_loan(form, today):
    ma_doc_gia = normalize_loan_code(
        form.get("ma_doc_gia")
    )

    if not ma_doc_gia or len(ma_doc_gia) > 10:
        raise LoanCreationError(
            "Vui lòng lựa chọn độc giả hợp lệ."
        )

    try:
        ngay_muon = date.fromisoformat(
            form.get("ngay_muon", "")
        )
        han_tra = date.fromisoformat(
            form.get("han_tra", "")
        )
    except (ValueError, TypeError):
        raise LoanCreationError(
            "Ngày mượn hoặc hạn trả không hợp lệ."
        )

    if ngay_muon > today:
        raise LoanCreationError(
            "Ngày mượn không được lớn hơn ngày hiện tại."
        )

    if han_tra < ngay_muon:
        raise LoanCreationError(
            "Hạn trả không được nhỏ hơn ngày mượn."
        )

    selected_books = [
        normalize_loan_code(value)
        for value in form.getlist("ma_cuon_sach")
    ]

    if not selected_books:
        raise LoanCreationError(
            "Vui lòng lựa chọn ít nhất một cuốn sách."
        )

    if any(
        not code or len(code) > 10
        for code in selected_books
    ):
        raise LoanCreationError(
            "Danh sách chứa mã cuốn sách không hợp lệ."
        )

    if len(selected_books) != len(set(selected_books)):
        raise LoanCreationError(
            "Không được chọn trùng một cuốn sách."
        )

    return {
        "ma_doc_gia": ma_doc_gia,
        "ngay_muon": ngay_muon,
        "han_tra": han_tra,
        "selected_books": selected_books
    }


LOAN_CREATION_ERRORS = {
    "PM01": "Mã phiếu, độc giả hoặc nhân viên không hợp lệ.",
    "PM02": "Ngày mượn và hạn trả không được để trống.",
    "PM03": "Ngày mượn không được ở tương lai.",
    "PM04": "Hạn trả không được nhỏ hơn ngày mượn.",
    "PM05": "Danh sách sách không hợp lệ.",
    "PM06": "Phiếu mượn phải có ít nhất một cuốn sách.",
    "PM07": "Dữ liệu chi tiết mượn không hợp lệ.",
    "PM08": "Thiếu mã chi tiết hoặc mã cuốn sách.",
    "PM09": "Mã chi tiết hoặc mã cuốn sách không hợp lệ.",
    "PM10": "Độc giả không tồn tại.",
    "PM11": "Nhân viên không tồn tại.",
    "PM12": "Mã phiếu mượn đã tồn tại.",
    "MUON01": "Thông tin trả sách ban đầu không hợp lệ.",
    "MUON02": "Phiếu mượn không tồn tại.",
    "MUON03": "Ngày mượn không hợp lệ.",
    "MUON04": "Cuốn sách không tồn tại.",
    "MUON05": "Cuốn sách bị hư hỏng hoặc đã mất.",
    "MUON06": "Ngày mượn không được trước ngày nhập sách.",
    "MUON07": "Cuốn sách đã được người khác mượn.",
    "MUON08": "Ngày mượn bị trùng với lịch sử mượn sách."
}


def get_loan_error_message(exc):
    message = str(exc)

    if exc.errno == 1062:
        if "UQ_CTM_DangMuon" in message:
            return (
                "Một hoặc nhiều cuốn sách vừa được mượn. "
                "Vui lòng kiểm tra lại danh sách."
            )

        return "Dữ liệu bị trùng. Vui lòng kiểm tra lại."

    if exc.errno in (1205, 1213):
        return (
            "Hệ thống đang xử lý một giao dịch khác. "
            "Vui lòng kiểm tra và thử lại."
        )

    if exc.errno == 1452:
        return "Độc giả, nhân viên hoặc cuốn sách không tồn tại."

    if exc.sqlstate == "45000":
        for code, text in LOAN_CREATION_ERRORS.items():
            if code in message:
                return text

    return (
        "Không thể xác nhận kết quả lập phiếu. "
        "Vui lòng kiểm tra danh sách phiếu trước khi thử lại."
    )


def create_loan_transaction(
    ma_doc_gia,
    ma_nhan_vien,
    ngay_muon,
    han_tra,
    selected_books
):
    selected_books = sorted(selected_books)
    used_detail_codes = set()
    details = []

    for ma_cuon_sach in selected_books:
        ma_chi_tiet = generate_loan_code("CT")

        while ma_chi_tiet in used_detail_codes:
            ma_chi_tiet = generate_loan_code("CT")

        used_detail_codes.add(ma_chi_tiet)
        details.append({
            "MaChiTiet": ma_chi_tiet,
            "MaCuonSach": ma_cuon_sach
        })

    ma_phieu = generate_loan_code("PM")
    connection = None
    cursor = None

    try:
        connection = get_db_connection()

        if connection is None:
            raise RuntimeError(
                "Không thể khởi tạo kết nối Database."
            )

        cursor = connection.cursor(
            dictionary=True,
            buffered=True
        )

        result_sets = call_stored_procedure(
            cursor,
            "SP_TaoPhieuMuon",
            (
                ma_phieu,
                ma_doc_gia,
                ma_nhan_vien,
                ngay_muon,
                han_tra,
                json.dumps(details, ensure_ascii=False)
            )
        )

        if (
            len(result_sets) != 1
            or len(result_sets[0]) != 1
        ):
            raise RuntimeError(
                "Kết quả SP_TaoPhieuMuon không hợp lệ."
            )

        result = result_sets[0][0]

        if (
            result.get("KetQua") != "ThanhCong"
            or result.get("MaPhieu") != ma_phieu
            or int(result.get("SoCuonSach", -1))
                != len(selected_books)
        ):
            raise RuntimeError(
                "Không xác nhận được kết quả lập phiếu."
            )

        return result

    except Exception:
        current_app.logger.exception(
            "Lỗi lập phiếu mượn, mã dự kiến: %s",
            ma_phieu
        )

        if connection is not None and connection.in_transaction:
            try:
                connection.rollback()
            except Error:
                current_app.logger.exception(
                    "Không thể rollback giao dịch lập phiếu."
                )

        raise

    finally:
        if cursor is not None:
            try:
                cursor.close()
            except Error:
                current_app.logger.exception(
                    "Không thể đóng Cursor lập phiếu."
                )

        if connection is not None:
            try:
                connection.close()
            except Error:
                current_app.logger.exception(
                    "Không thể đóng Connection lập phiếu."
                )


# ==================================================
# ROUTE LẬP PHIẾU MƯỢN
# ==================================================

@phieumuon_bp.route(
    "/them",
    methods=["GET", "POST"]
)
def create():
    current_user = g.get("current_user")

    if not current_user or not current_user.get("MaNhanVien"):
        abort(403)

    try:
        form_data = get_loan_form_data()
    except Error:
        current_app.logger.exception(
            "Không thể tải dữ liệu lập phiếu."
        )
        abort(503)
    except Exception:
        current_app.logger.exception(
            "Không thể xử lý dữ liệu form lập phiếu."
        )
        abort(500)

    today = form_data["today"]
    values = {
        "ma_doc_gia": "",
        "ngay_muon": today.isoformat(),
        "han_tra": (
            today + timedelta(days=14)
        ).isoformat(),
        "selected_books": []
    }
    response_status = 200

    if request.method == "POST":
        values = {
            "ma_doc_gia": normalize_loan_code(
                request.form.get("ma_doc_gia")
            ),
            "ngay_muon": request.form.get(
                "ngay_muon", ""
            ),
            "han_tra": request.form.get(
                "han_tra", ""
            ),
            "selected_books": [
                normalize_loan_code(value)
                for value in request.form.getlist(
                    "ma_cuon_sach"
                )
            ]
        }

        try:
            data = validate_create_loan(
                request.form,
                today
            )

            reader_codes = {
                item["MaDocGia"]
                for item in form_data["readers"]
            }

            if data["ma_doc_gia"] not in reader_codes:
                raise LoanCreationError(
                    "Độc giả không tồn tại."
                )

            available_codes = {
                item["MaCuonSach"]
                for item in form_data["available_books"]
            }
            unavailable_books = [
                code
                for code in data["selected_books"]
                if code not in available_codes
            ]

            if unavailable_books:
                raise LoanCreationError(
                    "Các cuốn sách sau không còn có sẵn: "
                    + ", ".join(unavailable_books)
                )

            result = create_loan_transaction(
                ma_doc_gia=data["ma_doc_gia"],
                ma_nhan_vien=current_user["MaNhanVien"],
                ngay_muon=data["ngay_muon"],
                han_tra=data["han_tra"],
                selected_books=data["selected_books"]
            )

            flash(
                f"Lập phiếu {result['MaPhieu']} thành công "
                f"với {result['SoCuonSach']} cuốn sách.",
                "success"
            )

            return redirect(
                url_for(
                    "phieumuon.detail",
                    ma_phieu=result["MaPhieu"]
                )
            )

        except LoanCreationError as exc:
            flash(str(exc), "danger")
            response_status = 400

        except Error as exc:
            flash(
                get_loan_error_message(exc),
                "danger"
            )
            response_status = 409

            try:
                form_data = get_loan_form_data()
                today = form_data["today"]
            except Error:
                current_app.logger.exception(
                    "Không thể tải lại dữ liệu lập phiếu."
                )
                abort(503)
            except Exception:
                current_app.logger.exception(
                    "Không thể xử lý lại dữ liệu lập phiếu."
                )
                abort(500)

        except Exception:
            current_app.logger.exception(
                "Không xác nhận được kết quả lập phiếu."
            )
            flash(
                "Không xác nhận được kết quả lập phiếu. "
                "Hãy kiểm tra danh sách phiếu trước khi thực hiện lại.",
                "danger"
            )
            response_status = 500

    return render_template(
        "phieumuon/create.html",
        readers=form_data["readers"],
        available_books=form_data["available_books"],
        today=today,
        values=values,
        employee=current_user
    ), response_status




# ==================================================
# MODULE TRẢ SÁCH
# ==================================================

class LoanReturnError(Exception):
    pass


RETURN_CONDITION_LABELS = {
    "Tot": "Tốt",
    "HuHong": "Hư hỏng"
}


def get_database_today():

    conn = None
    cursor = None

    try:

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT CURDATE() AS Today")

        return cursor.fetchone()["Today"]

    finally:

        if cursor is not None:
            cursor.close()

        if conn is not None:
            conn.close()


# ==================================================
# VALIDATION TRẢ SÁCH
# ==================================================

def validate_return_form(form, loan, loan_details, today):

    # 1. Kiểm tra ngày trả.
    try:

        ngay_tra = date.fromisoformat(
            form.get("ngay_tra", "")
        )

    except (ValueError, TypeError):

        raise LoanReturnError(
            "Ngày trả sách không hợp lệ."
        )

    if ngay_tra < loan["NgayMuon"]:

        raise LoanReturnError(
            "Ngày trả không được trước ngày mượn."
        )

    if ngay_tra > today:

        raise LoanReturnError(
            "Ngày trả không được ở tương lai."
        )

    # 2. Lấy danh sách chi tiết được chọn.
    selected_codes = [
        normalize_loan_code(code)
        for code in form.getlist("ma_chi_tiet")
    ]

    if not selected_codes:

        raise LoanReturnError(
            "Vui lòng chọn ít nhất một cuốn sách cần trả."
        )

    if any(
        not code or len(code) > 10
        for code in selected_codes
    ):

        raise LoanReturnError(
            "Mã chi tiết mượn không hợp lệ."
        )

    if len(selected_codes) != len(set(selected_codes)):

        raise LoanReturnError(
            "Không được chọn trùng một cuốn sách."
        )

    # 3. Chỉ chấp nhận sách chưa trả thuộc phiếu.
    returnable_details = {
        item["MaChiTiet"]: item
        for item in loan_details
        if item["NgayTra"] is None
    }

    return_items = []

    for ma_chi_tiet in selected_codes:

        if ma_chi_tiet not in returnable_details:

            raise LoanReturnError(
                f"Chi tiết {ma_chi_tiet} không thuộc phiếu "
                "hoặc sách đã được trả."
            )

        # 4. Kiểm tra tình trạng lúc trả.
        tinh_trang = form.get(
            f"tinh_trang_{ma_chi_tiet}",
            ""
        ).strip()

        if tinh_trang not in RETURN_CONDITION_LABELS:

            raise LoanReturnError(
                f"Tình trạng lúc trả của "
                f"{ma_chi_tiet} không hợp lệ."
            )

        return_items.append({
            "MaChiTiet": ma_chi_tiet,
            "TinhTrangLucTra": tinh_trang
        })

    return ngay_tra, return_items




# ==================================================
# MODULE TRẢ SÁCH
# ==================================================

class LoanReturnError(Exception):
    pass


RETURN_CONDITION_LABELS = {
    "Tot": "Tốt",
    "HuHong": "Hư hỏng"
}


def get_database_today():

    conn = None
    cursor = None

    try:

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT CURDATE() AS Today")

        return cursor.fetchone()["Today"]

    finally:

        if cursor is not None:
            cursor.close()

        if conn is not None:
            conn.close()


# ==================================================
# VALIDATION TRẢ SÁCH
# ==================================================

def validate_return_form(form, loan, loan_details, today):

    # 1. Kiểm tra ngày trả.
    try:

        ngay_tra = date.fromisoformat(
            form.get("ngay_tra", "")
        )

    except (ValueError, TypeError):

        raise LoanReturnError(
            "Ngày trả sách không hợp lệ."
        )

    if ngay_tra < loan["NgayMuon"]:

        raise LoanReturnError(
            "Ngày trả không được trước ngày mượn."
        )

    if ngay_tra > today:

        raise LoanReturnError(
            "Ngày trả không được ở tương lai."
        )

    # 2. Lấy danh sách chi tiết được chọn.
    selected_codes = [
        normalize_loan_code(code)
        for code in form.getlist("ma_chi_tiet")
    ]

    if not selected_codes:

        raise LoanReturnError(
            "Vui lòng chọn ít nhất một cuốn sách cần trả."
        )

    if any(
        not code or len(code) > 10
        for code in selected_codes
    ):

        raise LoanReturnError(
            "Mã chi tiết mượn không hợp lệ."
        )

    if len(selected_codes) != len(set(selected_codes)):

        raise LoanReturnError(
            "Không được chọn trùng một cuốn sách."
        )

    # 3. Chỉ chấp nhận sách chưa trả thuộc phiếu.
    returnable_details = {
        item["MaChiTiet"]: item
        for item in loan_details
        if item["NgayTra"] is None
    }

    return_items = []

    for ma_chi_tiet in selected_codes:

        if ma_chi_tiet not in returnable_details:

            raise LoanReturnError(
                f"Chi tiết {ma_chi_tiet} không thuộc phiếu "
                "hoặc sách đã được trả."
            )

        # 4. Kiểm tra tình trạng lúc trả.
        tinh_trang = form.get(
            f"tinh_trang_{ma_chi_tiet}",
            ""
        ).strip()

        if tinh_trang not in RETURN_CONDITION_LABELS:

            raise LoanReturnError(
                f"Tình trạng lúc trả của "
                f"{ma_chi_tiet} không hợp lệ."
            )

        return_items.append({
            "MaChiTiet": ma_chi_tiet,
            "TinhTrangLucTra": tinh_trang
        })

    return ngay_tra, return_items


# ==================================================
# TRANSACTION TRẢ MỘT CUỐN SÁCH
# ==================================================

def return_single_book(
    ma_phieu,
    ma_chi_tiet,
    ngay_tra,
    tinh_trang
):

    conn = None
    cursor = None

    try:

        conn = get_db_connection()

        # SP_TraSach không tự COMMIT.
        conn.start_transaction()

        cursor = conn.cursor(dictionary=True)

        # Kiểm tra và khóa phiếu trước.
        cursor.execute("""
            SELECT MaPhieu
            FROM PHIEUMUON
            WHERE MaPhieu = %s
            FOR UPDATE
        """, (ma_phieu,))

        if cursor.fetchone() is None:

            raise LoanReturnError(
                "Phiếu mượn không tồn tại."
            )

        # Kiểm tra và khóa chi tiết mượn.
        cursor.execute("""
            SELECT
                MaChiTiet,
                MaPhieu,
                NgayTra
            FROM CHITIETMUON
            WHERE MaChiTiet = %s
            FOR UPDATE
        """, (ma_chi_tiet,))

        detail = cursor.fetchone()

        if detail is None:

            raise LoanReturnError(
                "Chi tiết mượn không tồn tại."
            )

        if detail["MaPhieu"] != ma_phieu:

            raise LoanReturnError(
                "Cuốn sách không thuộc phiếu mượn này."
            )

        if detail["NgayTra"] is not None:

            raise LoanReturnError(
                "Cuốn sách này đã được trả."
            )

        # Gọi Stored Procedure.
        cursor.callproc(
            "SP_TraSach",
            (
                ma_chi_tiet,
                ngay_tra,
                tinh_trang
            )
        )

        result_sets = []

        for result in cursor.stored_results():

            try:
                result_sets.append(result.fetchall())

            finally:
                result.close()

        if (
            len(result_sets) != 1
            or len(result_sets[0]) != 1
        ):

            raise RuntimeError(
                "Kết quả SP_TraSach không hợp lệ."
            )

        result = result_sets[0][0]

        if (
            result.get("KetQua") != "ThanhCong"
            or result.get("MaChiTiet") != ma_chi_tiet
            or result.get("MaPhieu") != ma_phieu
            or result.get("NgayTra") != ngay_tra
            or result.get("TinhTrangLucTra") != tinh_trang
        ):

            raise RuntimeError(
                "Không xác nhận được kết quả trả sách."
            )

        # Chỉ COMMIT khi mọi thao tác thành công.
        conn.commit()

        return {
            "MaPhieu": ma_phieu,
            "SoCuonVuaTra": 1,
            "KetQua": "ThanhCong"
        }

    except Exception:

        if conn is not None and conn.in_transaction:
            conn.rollback()

        raise

    finally:

        if cursor is not None:
            cursor.close()

        if conn is not None:
            conn.close()



# ==================================================
# TRANSACTION TRẢ NHIỀU CUỐN SÁCH
# ==================================================

def return_multiple_books(
    ma_phieu,
    ngay_tra,
    return_items
):

    conn = None
    cursor = None

    try:

        # Sử dụng kết nối mới.
        conn = get_db_connection()

        cursor = conn.cursor(dictionary=True)

        return_items = sorted(
            return_items,
            key=lambda item: item["MaChiTiet"]
        )

        # SP_TraNhieuSach tự quản lý Transaction.
        # Không gọi conn.start_transaction().

        cursor.callproc(
            "SP_TraNhieuSach",
            (
                ma_phieu,
                ngay_tra,
                json.dumps(
                    return_items,
                    ensure_ascii=False
                )
            )
        )

        result_sets = []

        for result in cursor.stored_results():

            try:
                result_sets.append(result.fetchall())

            finally:
                result.close()

        # Result Set 1: Tổng hợp kết quả.
        # Result Set 2: Danh sách sách vừa trả.

        if (
            len(result_sets) != 2
            or len(result_sets[0]) != 1
        ):

            raise RuntimeError(
                "Kết quả SP_TraNhieuSach không hợp lệ."
            )

        summary = result_sets[0][0]
        returned_details = result_sets[1]

        if (
            summary.get("KetQua") != "ThanhCong"
            or summary.get("MaPhieu") != ma_phieu
            or int(summary.get("SoCuonVuaTra", -1))
                != len(return_items)
            or len(returned_details) != len(return_items)
        ):

            raise RuntimeError(
                "Không xác nhận được kết quả trả nhiều sách."
            )

        expected_codes = {
            item["MaChiTiet"]
            for item in return_items
        }

        actual_codes = {
            item["MaChiTiet"]
            for item in returned_details
        }

        if expected_codes != actual_codes:

            raise RuntimeError(
                "Danh sách sách đã trả không khớp."
            )

        # Không cần COMMIT tại Flask.
        # Stored Procedure đã COMMIT.

        return summary

    except Exception:

        if conn is not None and conn.in_transaction:
            conn.rollback()

        raise

    finally:

        if cursor is not None:
            cursor.close()

        if conn is not None:
            conn.close()



# ==================================================
# ĐIỀU PHỐI NGHIỆP VỤ TRẢ SÁCH
# ==================================================

def return_books_transaction(
    ma_phieu,
    ngay_tra,
    return_items
):

    if not return_items:

        raise LoanReturnError(
            "Danh sách sách cần trả không được để trống."
        )

    if len(return_items) == 1:

        item = return_items[0]

        return return_single_book(
            ma_phieu=ma_phieu,
            ma_chi_tiet=item["MaChiTiet"],
            ngay_tra=ngay_tra,
            tinh_trang=item["TinhTrangLucTra"]
        )

    return return_multiple_books(
        ma_phieu=ma_phieu,
        ngay_tra=ngay_tra,
        return_items=return_items
    )




# ==================================================
# XỬ LÝ LỖI TRẢ SÁCH
# ==================================================

RETURN_ERROR_MESSAGES = {

    # SP_TraSach
    "TS01": "Mã chi tiết mượn không hợp lệ.",
    "TS02": "Ngày trả không được để trống.",
    "TS03": "Ngày trả không được ở tương lai.",
    "TS04": "Tình trạng lúc trả không hợp lệ.",
    "TS05": "Sách không tồn tại hoặc đã được trả.",

    # SP_TraNhieuSach
    "TNS01": "Mã phiếu mượn không hợp lệ.",
    "TNS02": "Ngày trả không được để trống.",
    "TNS03": "Ngày trả không được ở tương lai.",
    "TNS04": "Danh sách sách cần trả không hợp lệ.",
    "TNS05": "Phải chọn ít nhất một cuốn sách.",
    "TNS06": "Dữ liệu chi tiết trả không hợp lệ.",
    "TNS07": "Thiếu mã chi tiết hoặc tình trạng sách.",
    "TNS08": "Mã chi tiết mượn không hợp lệ.",
    "TNS09": "Tình trạng lúc trả không hợp lệ.",
    "TNS10": "Danh sách chứa mã chi tiết bị trùng.",
    "TNS11": "Phiếu mượn không tồn tại.",
    "TNS12": "Ngày trả không được trước ngày mượn.",
    "TNS13": "Chi tiết mượn không tồn tại.",
    "TNS14": "Cuốn sách không thuộc phiếu mượn.",
    "TNS15": "Một hoặc nhiều cuốn sách đã được trả.",
    "TNS16": "Không thể cập nhật chi tiết mượn.",

    # Trigger
    "TRA01": "Không được thay đổi thông tin định danh.",
    "TRA02": "Cuốn sách đã được trả trước đó.",
    "TRA03": "Ngày trả không được để trống.",
    "TRA04": "Tình trạng lúc trả không hợp lệ.",
    "TRA05": "Phiếu mượn không tồn tại.",
    "TRA06": "Ngày trả không được trước ngày mượn.",
    "TRA07": "Ngày trả không được ở tương lai."
}


def get_return_error_message(exc):

    if exc.errno in (1205, 1213):

        return (
            "Hệ thống đang xử lý một giao dịch khác. "
            "Vui lòng tải lại trang và thử lại."
        )

    if exc.sqlstate == "45000":

        message = str(exc)

        for code, text in RETURN_ERROR_MESSAGES.items():

            if code in message:
                return text

    return (
        "Không thể xác nhận kết quả trả sách. "
        "Vui lòng kiểm tra chi tiết phiếu "
        "trước khi thực hiện lại."
    )



# ==================================================
# ROUTE TRẢ SÁCH
# ==================================================

@phieumuon_bp.route(
    "/<ma_phieu>/tra-sach",
    methods=["GET", "POST"]
)
def return_books(ma_phieu):

    ma_phieu = normalize_loan_code(ma_phieu)

    if not ma_phieu or len(ma_phieu) > 10:
        abort(400)

    # Lấy dữ liệu phiếu mượn.
    try:

        loan, loan_details = get_loan_detail(
            ma_phieu
        )

        today = get_database_today()

    except Error as exc:

        if (
            exc.sqlstate == "45000"
            and "CTPM02" in str(exc)
        ):
            abort(404)

        current_app.logger.exception(
            "Lỗi tải phiếu trả sách %s",
            ma_phieu
        )

        abort(500)

    except Exception:

        current_app.logger.exception(
            "Không thể tải dữ liệu trả sách."
        )

        abort(500)

    # Chỉ lấy các cuốn chưa trả.
    returnable_books = [
        item
        for item in loan_details
        if item["NgayTra"] is None
    ]

    if not returnable_books:

        flash(
            "Phiếu mượn không còn cuốn sách nào cần trả.",
            "info"
        )

        return redirect(
            url_for(
                "phieumuon.detail",
                ma_phieu=ma_phieu
            )
        )

    # Giá trị mặc định của form.
    values = {
        "ngay_tra": today.isoformat(),
        "selected_codes": [],
        "conditions": {}
    }

    response_status = 200

    if request.method == "POST":

        # Giữ dữ liệu khi Validation thất bại.
        values = {
            "ngay_tra": request.form.get(
                "ngay_tra", ""
            ),
            "selected_codes": [
                normalize_loan_code(code)
                for code in request.form.getlist(
                    "ma_chi_tiet"
                )
            ],
            "conditions": {
                item["MaChiTiet"]: request.form.get(
                    f"tinh_trang_{item['MaChiTiet']}",
                    "Tot"
                )
                for item in returnable_books
            }
        }

        try:

            ngay_tra, return_items = validate_return_form(
                request.form,
                loan,
                loan_details,
                today
            )

            result = return_books_transaction(
                ma_phieu=ma_phieu,
                ngay_tra=ngay_tra,
                return_items=return_items
            )

            flash(
                f"Trả thành công "
                f"{result['SoCuonVuaTra']} cuốn sách "
                f"thuộc phiếu {ma_phieu}.",
                "success"
            )

            # POST - Redirect - GET.
            return redirect(
                url_for(
                    "phieumuon.detail",
                    ma_phieu=ma_phieu
                )
            )

        except LoanReturnError as exc:

            flash(str(exc), "danger")
            response_status = 400

        except Error as exc:

            current_app.logger.exception(
                "Lỗi trả sách của phiếu %s",
                ma_phieu
            )

            flash(
                get_return_error_message(exc),
                "danger"
            )

            # Tải lại dữ liệu mới, tránh sử dụng
            # danh sách sách chưa trả đã lỗi thời.
            return redirect(
                url_for(
                    "phieumuon.return_books",
                    ma_phieu=ma_phieu
                )
            )

        except Exception:

            current_app.logger.exception(
                "Không xác nhận được kết quả trả sách %s",
                ma_phieu
            )

            flash(
                "Không xác nhận được kết quả giao dịch. "
                "Hãy kiểm tra trạng thái phiếu "
                "trước khi thực hiện lại.",
                "danger"
            )

            return redirect(
                url_for(
                    "phieumuon.detail",
                    ma_phieu=ma_phieu
                )
            )

    return render_template(
        "phieumuon/return.html",
        loan=loan,
        returnable_books=returnable_books,
        today=today,
        values=values,
        condition_labels=RETURN_CONDITION_LABELS,
        status_labels=LOAN_STATUS_LABELS,
        status_classes=LOAN_STATUS_CLASSES
    ), response_status