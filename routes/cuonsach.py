import re
import math

from datetime import date
from contextlib import contextmanager

import mysql.connector

from flask import (
    Blueprint,
    render_template,
    request,
    redirect,
    url_for,
    flash,
    abort,
    current_app
)

from database import get_db_connection


cuonsach_bp = Blueprint(
    "cuonsach",
    __name__,
    url_prefix="/cuonsach"
)


PAGE_SIZE = 5


CONDITIONS = {
    "Tot": "Tốt",
    "HuHong": "Hư hỏng",
    "Mat": "Mất"
}


STATUSES = {
    "CoSan": "Có sẵn",
    "DangMuon": "Đang mượn",
    "KhongKhaDung": "Không khả dụng"
}



@contextmanager
def db_session():

    connection = get_db_connection()

    try:

        cursor = connection.cursor(
            dictionary=True
        )

        try:

            yield connection, cursor

        except Exception:

            connection.rollback()
            raise

        finally:

            cursor.close()

    finally:

        connection.close()


COPY_QUERY = """
    SELECT
        cs.MaCuonSach,
        cs.MaSach,
        s.TenSach,
        cs.NgayNhap,
        cs.TinhTrangVatLy,

        CASE

            WHEN EXISTS (
                SELECT 1
                FROM CHITIETMUON ct
                WHERE ct.MaCuonSach = cs.MaCuonSach
                  AND ct.NgayTra IS NULL
            )
            THEN 'DangMuon'

            WHEN cs.TinhTrangVatLy = 'Tot'
            THEN 'CoSan'

            ELSE 'KhongKhaDung'

        END AS TrangThai,

        (
            SELECT COUNT(*)
            FROM CHITIETMUON ct
            WHERE ct.MaCuonSach = cs.MaCuonSach
        ) AS SoLuotMuon

    FROM CUONSACH cs

    INNER JOIN SACH s
        ON cs.MaSach = s.MaSach
"""




def get_books(cursor):

    cursor.execute("""
        SELECT
            MaSach,
            TenSach
        FROM SACH
        ORDER BY TenSach ASC
    """)

    return cursor.fetchall()


def get_copy(cursor, ma_cuon_sach, lock=False):

    sql = """
        SELECT *
        FROM CUONSACH
        WHERE MaCuonSach = %s
    """

    if lock:
        sql += " FOR UPDATE"

    cursor.execute(
        sql,
        (ma_cuon_sach,)
    )

    copy = cursor.fetchone()

    if copy is None:
        abort(404)

    return copy


def get_loan_info(cursor, ma_cuon_sach):

    cursor.execute("""
        SELECT

            COUNT(*) AS Total,

            COALESCE(
                SUM(ct.NgayTra IS NULL),
                0
            ) AS ActiveLoans,

            MIN(pm.NgayMuon) AS FirstBorrowDate

        FROM CHITIETMUON ct

        INNER JOIN PHIEUMUON pm
            ON ct.MaPhieu = pm.MaPhieu

        WHERE ct.MaCuonSach = %s

    """, (ma_cuon_sach,))

    return cursor.fetchone()


def render_copy_form(
    cursor,
    copy,
    mode,
    errors=None,
    loan_info=None,
    status=200
):

    cursor.execute(
        "SELECT CURDATE() AS Today"
    )

    today = cursor.fetchone()["Today"]

    return render_template(
        "cuonsach/form.html",
        copy=copy,
        books=get_books(cursor),
        conditions=CONDITIONS,
        mode=mode,
        errors=errors or {},
        loan_info=loan_info or {
            "Total": 0,
            "ActiveLoans": 0,
            "FirstBorrowDate": None
        },
        today=today,
        active_menu="cuonsach"
    ), status


# Kiểm tra dữ liệu đầu vào
def read_copy_form(ma_cuon_sach=None):

    return {

        "MaCuonSach": (
            ma_cuon_sach
            if ma_cuon_sach is not None
            else request.form.get(
                "MaCuonSach", ""
            ).strip().upper()
        ),

        "MaSach": request.form.get(
            "MaSach", ""
        ).strip(),

        "NgayNhap": request.form.get(
            "NgayNhap", ""
        ).strip(),

        "TinhTrangVatLy": request.form.get(
            "TinhTrangVatLy", ""
        ).strip()

    }


def validate_copy(
    cursor,
    copy,
    old_copy=None,
    loan_info=None
):

    errors = {}

    # 1. Kiểm tra mã cuốn sách

    if not re.fullmatch(
        r"[A-Za-z0-9]{1,10}",
        copy["MaCuonSach"]
    ):

        errors["MaCuonSach"] = (
            "Mã cuốn sách gồm 1-10 ký tự chữ hoặc số."
        )

    # 2. Kiểm tra đầu sách

    cursor.execute("""
        SELECT MaSach
        FROM SACH
        WHERE MaSach = %s
    """, (copy["MaSach"],))

    if cursor.fetchone() is None:

        errors["MaSach"] = (
            "Vui lòng chọn đầu sách hợp lệ."
        )

    # 3. Kiểm tra ngày nhập

    cursor.execute(
        "SELECT CURDATE() AS Today"
    )

    today = cursor.fetchone()["Today"]

    parsed_date = None

    try:

        if not re.fullmatch(
            r"\d{4}-\d{2}-\d{2}",
            copy["NgayNhap"]
        ):
            raise ValueError

        parsed_date = date.fromisoformat(
            copy["NgayNhap"]
        )

        if parsed_date.year < 1000:

            errors["NgayNhap"] = (
                "Ngày nhập nằm ngoài phạm vi DATE."
            )

        elif parsed_date > today:

            errors["NgayNhap"] = (
                "Ngày nhập không được lớn hơn ngày hiện tại."
            )

    except ValueError:

        errors["NgayNhap"] = (
            "Ngày nhập không hợp lệ."
        )

    # 4. Kiểm tra tình trạng vật lý

    if copy["TinhTrangVatLy"] not in CONDITIONS:

        errors["TinhTrangVatLy"] = (
            "Tình trạng vật lý không hợp lệ."
        )

    # 5. Kiểm tra trùng mã khi thêm

    if old_copy is None and "MaCuonSach" not in errors:

        cursor.execute("""
            SELECT MaCuonSach
            FROM CUONSACH
            WHERE MaCuonSach = %s
        """, (copy["MaCuonSach"],))

        if cursor.fetchone() is not None:

            errors["MaCuonSach"] = (
                "Mã cuốn sách đã tồn tại."
            )

    # 6. Kiểm tra nghiệp vụ khi chỉnh sửa

    if old_copy is not None and loan_info is not None:

        if loan_info["Total"] > 0:

            if copy["MaSach"] != old_copy["MaSach"]:

                errors["MaSach"] = (
                    "Không thể đổi đầu sách vì "
                    "cuốn sách đã có lịch sử mượn."
                )

        if loan_info["ActiveLoans"] > 0:

            if (
                copy["TinhTrangVatLy"]
                != old_copy["TinhTrangVatLy"]
            ):

                errors["TinhTrangVatLy"] = (
                    "Không thể đổi tình trạng vật lý "
                    "khi cuốn sách đang được mượn."
                )

        first_borrow = loan_info["FirstBorrowDate"]

        if (
            parsed_date is not None
            and first_borrow is not None
            and parsed_date > first_borrow
        ):

            errors["NgayNhap"] = (
                "Ngày nhập không được sau "
                "ngày mượn đầu tiên."
            )

    return errors


# Danh sách, tìm kiếm, lọc và phân trang
@cuonsach_bp.route("/")
def index():

    keyword = request.args.get(
        "q", ""
    ).strip()[:255]

    book_filter = request.args.get(
        "book", ""
    ).strip()

    condition = request.args.get(
        "condition", ""
    ).strip()

    status = request.args.get(
        "status", ""
    ).strip()

    page = request.args.get(
        "page", 1, type=int
    )

    page = max(1, page)

    # Kiểm tra giá trị bộ lọc

    if condition not in CONDITIONS:
        condition = ""

    if status not in STATUSES:
        status = ""

    conditions_sql = ["1 = 1"]
    params = []

    # 1. Tìm kiếm

    if keyword:

        pattern = f"%{keyword}%"

        conditions_sql.append("""
            (
                ds.MaCuonSach LIKE %s
                OR ds.MaSach LIKE %s
                OR ds.TenSach LIKE %s
            )
        """)

        params.extend([pattern] * 3)

    # 2. Lọc theo đầu sách

    if book_filter:

        conditions_sql.append(
            "ds.MaSach = %s"
        )

        params.append(book_filter)

    # 3. Lọc tình trạng vật lý

    if condition:

        conditions_sql.append(
            "ds.TinhTrangVatLy = %s"
        )

        params.append(condition)

    # 4. Lọc trạng thái mượn

    if status:

        conditions_sql.append(
            "ds.TrangThai = %s"
        )

        params.append(status)

    where_sql = " AND ".join(
        conditions_sql
    )

    try:

        with db_session() as (connection, cursor):

            # 5. Đếm tổng số bản ghi phù hợp

            count_sql = f"""
                SELECT COUNT(*) AS Total
                FROM ({COPY_QUERY}) AS ds
                WHERE {where_sql}
            """

            cursor.execute(
                count_sql,
                tuple(params)
            )

            total = cursor.fetchone()["Total"]

            # 6. Tính phân trang

            total_pages = max(
                1,
                math.ceil(total / PAGE_SIZE)
            )

            page = min(page, total_pages)

            offset = (page - 1) * PAGE_SIZE

            # 7. Truy vấn danh sách

            sql = f"""
                SELECT ds.*

                FROM ({COPY_QUERY}) AS ds

                WHERE {where_sql}

                ORDER BY ds.MaCuonSach ASC

                LIMIT %s OFFSET %s
            """

            query_params = params + [
                PAGE_SIZE,
                offset
            ]

            cursor.execute(
                sql,
                tuple(query_params)
            )

            copies = cursor.fetchall()

            # 8. Thống kê toàn bộ thư viện

            stats_sql = f"""
                SELECT

                    COUNT(*) AS TongCuonSach,

                    COALESCE(
                        SUM(ds.TrangThai = 'CoSan'),
                        0
                    ) AS CoSan,

                    COALESCE(
                        SUM(ds.TrangThai = 'DangMuon'),
                        0
                    ) AS DangMuon,

                    COALESCE(
                        SUM(ds.TrangThai = 'KhongKhaDung'),
                        0
                    ) AS KhongKhaDung

                FROM ({COPY_QUERY}) AS ds
            """

            cursor.execute(stats_sql)

            stats = cursor.fetchone()

            books = get_books(cursor)

        return render_template(
            "cuonsach/list.html",
            copies=copies,
            books=books,
            conditions=CONDITIONS,
            statuses=STATUSES,
            stats=stats,
            keyword=keyword,
            book_filter=book_filter,
            condition=condition,
            status=status,
            page=page,
            total_pages=total_pages,
            total=total,
            offset=offset,
            active_menu="cuonsach"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi tai danh sach cuon sach"
        )

        abort(503)


# Xem chi tiết và lịch sử mượn trả
@cuonsach_bp.route("/<ma_cuon_sach>")
def detail(ma_cuon_sach):

    try:

        with db_session() as (connection, cursor):

            # Lấy thông tin cuốn sách

            sql = f"""
                SELECT *
                FROM ({COPY_QUERY}) AS ds
                WHERE ds.MaCuonSach = %s
            """

            cursor.execute(
                sql,
                (ma_cuon_sach,)
            )

            copy = cursor.fetchone()

            if copy is None:
                abort(404)

            # Lấy lịch sử mượn trả

            cursor.execute("""
                SELECT

                    ct.MaChiTiet,
                    pm.MaPhieu,
                    dg.MaDocGia,
                    dg.HoTen,

                    pm.NgayMuon,
                    pm.HanTra,
                    ct.NgayTra,
                    ct.TinhTrangLucTra,

                    CASE

                        WHEN ct.NgayTra IS NOT NULL
                        THEN 'DaTra'

                        WHEN pm.HanTra < CURDATE()
                        THEN 'QuaHan'

                        ELSE 'DangMuon'

                    END AS TrangThaiMuon

                FROM CHITIETMUON ct

                INNER JOIN PHIEUMUON pm
                    ON ct.MaPhieu = pm.MaPhieu

                INNER JOIN DOCGIA dg
                    ON pm.MaDocGia = dg.MaDocGia

                WHERE ct.MaCuonSach = %s

                ORDER BY
                    pm.NgayMuon DESC,
                    ct.MaChiTiet DESC

            """, (ma_cuon_sach,))

            history = cursor.fetchall()

        return render_template(
            "cuonsach/detail.html",
            copy=copy,
            history=history,
            conditions=CONDITIONS,
            statuses=STATUSES,
            active_menu="cuonsach"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi xem chi tiet cuon sach"
        )

        abort(503)


# Thêm cuốn sách
@cuonsach_bp.route(
    "/add",
    methods=["GET", "POST"]
)
def add():

    copy = {
        "MaCuonSach": "",
        "MaSach": request.args.get("book", ""),
        "NgayNhap": "",
        "TinhTrangVatLy": "Tot"
    }

    try:

        with db_session() as (connection, cursor):

            # 1. Hiển thị biểu mẫu

            if request.method == "GET":

                cursor.execute(
                    "SELECT CURDATE() AS Today"
                )

                copy["NgayNhap"] = (
                    cursor.fetchone()["Today"]
                )

                return render_copy_form(
                    cursor,
                    copy,
                    mode="add"
                )

            # 2. Bắt đầu Transaction

            connection.start_transaction()

            # 3. Nhận dữ liệu

            copy = read_copy_form()

            # 4. Kiểm tra dữ liệu

            errors = validate_copy(
                cursor,
                copy
            )

            if errors:

                connection.rollback()

                return render_copy_form(
                    cursor,
                    copy,
                    mode="add",
                    errors=errors,
                    status=400
                )

            # 5. Thêm cuốn sách

            cursor.execute("""
                INSERT INTO CUONSACH (
                    MaCuonSach,
                    MaSach,
                    NgayNhap,
                    TinhTrangVatLy
                )

                VALUES (%s, %s, %s, %s)

            """, (

                copy["MaCuonSach"],
                copy["MaSach"],
                copy["NgayNhap"],
                copy["TinhTrangVatLy"]

            ))

            # 6. Lưu Transaction

            connection.commit()

        flash(
            "Thêm cuốn sách thành công!",
            "success"
        )

        return redirect(
            url_for(
                "cuonsach.detail",
                ma_cuon_sach=copy["MaCuonSach"]
            )
        )

    except mysql.connector.IntegrityError as error:

        if error.errno == 1062:

            message = "Mã cuốn sách đã tồn tại."

        elif error.errno == 1452:

            message = "Đầu sách được chọn không tồn tại."

        else:

            message = "Dữ liệu vi phạm ràng buộc."

        flash(message, "danger")

        return redirect(
            url_for("cuonsach.add")
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi them cuon sach"
        )

        abort(503)


# Update cuốn sách
@cuonsach_bp.route(
    "/<ma_cuon_sach>/edit",
    methods=["GET", "POST"]
)
def edit(ma_cuon_sach):

    try:

        with db_session() as (connection, cursor):

            # 1. Hiển thị dữ liệu hiện tại

            if request.method == "GET":

                copy = get_copy(
                    cursor,
                    ma_cuon_sach
                )

                loan_info = get_loan_info(
                    cursor,
                    ma_cuon_sach
                )

                return render_copy_form(
                    cursor,
                    copy,
                    mode="edit",
                    loan_info=loan_info
                )

            # 2. Bắt đầu Transaction

            connection.start_transaction(
                isolation_level="READ COMMITTED"
            )

            # 3. Khóa bản ghi cuốn sách

            old_copy = get_copy(
                cursor,
                ma_cuon_sach,
                lock=True
            )

            # 4. Kiểm tra lịch sử mượn

            loan_info = get_loan_info(
                cursor,
                ma_cuon_sach
            )

            # 5. Nhận dữ liệu mới

            copy = read_copy_form(
                ma_cuon_sach=ma_cuon_sach
            )

            # 6. Kiểm tra dữ liệu

            errors = validate_copy(
                cursor,
                copy,
                old_copy=old_copy,
                loan_info=loan_info
            )

            if errors:

                connection.rollback()

                return render_copy_form(
                    cursor,
                    copy,
                    mode="edit",
                    errors=errors,
                    loan_info=loan_info,
                    status=400
                )

            # 7. Cập nhật cuốn sách

            cursor.execute("""
                UPDATE CUONSACH

                SET
                    MaSach = %s,
                    NgayNhap = %s,
                    TinhTrangVatLy = %s

                WHERE MaCuonSach = %s

            """, (

                copy["MaSach"],
                copy["NgayNhap"],
                copy["TinhTrangVatLy"],
                ma_cuon_sach

            ))

            # 8. Lưu Transaction

            connection.commit()

        flash(
            "Cập nhật cuốn sách thành công!",
            "success"
        )

        return redirect(
            url_for(
                "cuonsach.detail",
                ma_cuon_sach=ma_cuon_sach
            )
        )

    except mysql.connector.IntegrityError:

        flash(
            "Không thể cập nhật do vi phạm ràng buộc.",
            "danger"
        )

        return redirect(
            url_for(
                "cuonsach.edit",
                ma_cuon_sach=ma_cuon_sach
            )
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi cap nhat cuon sach"
        )

        abort(503)

# Xoá cuốn sách
@cuonsach_bp.route(
    "/<ma_cuon_sach>/delete",
    methods=["POST"]
)
def delete(ma_cuon_sach):

    try:

        with db_session() as (connection, cursor):

            # 1. Bắt đầu Transaction

            connection.start_transaction(
                isolation_level="READ COMMITTED"
            )

            # 2. Kiểm tra và khóa cuốn sách

            get_copy(
                cursor,
                ma_cuon_sach,
                lock=True
            )

            # 3. Kiểm tra lịch sử mượn trả

            cursor.execute("""
                SELECT COUNT(*) AS Total

                FROM CHITIETMUON

                WHERE MaCuonSach = %s

            """, (ma_cuon_sach,))

            total = cursor.fetchone()["Total"]

            # 4. Từ chối xóa nếu có lịch sử

            if total > 0:

                connection.rollback()

                flash(
                    "Không thể xóa cuốn sách vì "
                    "đã có lịch sử mượn trả.",
                    "warning"
                )

                return redirect(
                    url_for(
                        "cuonsach.detail",
                        ma_cuon_sach=ma_cuon_sach
                    )
                )

            # 5. Xóa cuốn sách

            cursor.execute("""
                DELETE FROM CUONSACH

                WHERE MaCuonSach = %s

            """, (ma_cuon_sach,))

            # 6. Lưu Transaction

            connection.commit()

        flash(
            f"Đã xóa cuốn sách {ma_cuon_sach}.",
            "success"
        )

        return redirect(
            url_for("cuonsach.index")
        )

    except mysql.connector.IntegrityError as error:

        if error.errno == 1451:

            message = (
                "Không thể xóa vì cuốn sách "
                "đang được dữ liệu khác tham chiếu."
            )

        else:

            message = "Thao tác xóa vi phạm ràng buộc."

        flash(message, "danger")

        return redirect(
            url_for("cuonsach.index")
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi xoa cuon sach"
        )

        abort(503)