import re
import math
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


sach_bp = Blueprint(
    "sach",
    __name__,
    url_prefix="/sach"
)

PAGE_SIZE = 5


@contextmanager
def db_session():
    connection = get_db_connection()

    try:
        cursor = connection.cursor(dictionary=True)

        try:
            yield connection, cursor

        except Exception:
            connection.rollback()
            raise

        finally:
            cursor.close()

    finally:
        connection.close()


def get_categories(cursor):
    cursor.execute("""
        SELECT MaTheLoai, TenTheLoai
        FROM THELOAI
        ORDER BY TenTheLoai
    """)

    return cursor.fetchall()


def get_authors(cursor):
    cursor.execute("""
        SELECT MaTacGia, TenTacGia
        FROM TACGIA
        ORDER BY TenTacGia
    """)

    return cursor.fetchall()


def get_book(cursor, ma_sach, lock=False):

    sql = """
        SELECT *
        FROM SACH
        WHERE MaSach = %s
    """

    if lock:
        sql += " FOR UPDATE"

    cursor.execute(sql, (ma_sach,))

    book = cursor.fetchone()

    if book is None:
        abort(404)

    return book


def get_book_authors(cursor, ma_sach):

    cursor.execute("""
        SELECT
            tg.MaTacGia,
            tg.TenTacGia
        FROM SACH_TACGIA stg
        INNER JOIN TACGIA tg
            ON stg.MaTacGia = tg.MaTacGia
        WHERE stg.MaSach = %s
        ORDER BY tg.TenTacGia
    """, (ma_sach,))

    return cursor.fetchall()


def render_book_form(
    cursor,
    book,
    selected_authors,
    mode,
    errors=None,
    status=200
):

    return render_template(
        "sach/form.html",
        book=book,
        categories=get_categories(cursor),
        authors=get_authors(cursor),
        selected_authors=selected_authors,
        mode=mode,
        errors=errors or {},
        active_menu="sach"
    ), status





def read_book_form(ma_sach=None):

    book = {
        "MaSach": (
            ma_sach if ma_sach is not None
            else request.form.get("MaSach", "").strip().upper()
        ),

        "TenSach": request.form.get(
            "TenSach", ""
        ).strip(),

        "ISBN": request.form.get(
            "ISBN", ""
        ).strip().upper(),

        "NamXuatBan": request.form.get(
            "NamXuatBan", ""
        ).strip(),

        "NhaXuatBan": request.form.get(
            "NhaXuatBan", ""
        ).strip(),

        "LanTaiBan": request.form.get(
            "LanTaiBan", "0"
        ).strip(),

        "MoTa": request.form.get(
            "MoTa", ""
        ).strip(),

        "MaTheLoai": request.form.get(
            "MaTheLoai", ""
        ).strip()
    }

    selected_authors = list(dict.fromkeys(
        request.form.getlist("MaTacGia")
    ))

    return book, selected_authors


def validate_book(
    cursor,
    book,
    selected_authors,
    is_edit=False
):

    errors = {}

    # 1. Kiểm tra mã sách
    if not re.fullmatch(
        r"[A-Za-z0-9]{1,10}",
        book["MaSach"]
    ):
        errors["MaSach"] = (
            "Mã sách gồm 1-10 ký tự chữ hoặc số."
        )

    # 2. Kiểm tra tên sách
    if not book["TenSach"]:
        errors["TenSach"] = (
            "Tên sách không được để trống."
        )

    elif len(book["TenSach"]) > 255:
        errors["TenSach"] = (
            "Tên sách không được vượt quá 255 ký tự."
        )

    # 3. Kiểm tra ISBN
    isbn = book["ISBN"]

    if isbn and not re.fullmatch(
        r"(?:[0-9]{13}|[0-9]{9}[0-9X])",
        isbn
    ):
        errors["ISBN"] = (
            "ISBN phải có định dạng 10 hoặc 13 ký tự."
        )

    # 4. Kiểm tra năm xuất bản
    if book["NamXuatBan"]:

        cursor.execute(
            "SELECT YEAR(CURDATE()) AS NamHienTai"
        )

        current_year = cursor.fetchone()["NamHienTai"]

        try:
            year = int(book["NamXuatBan"])

            if not 1901 <= year <= min(
                current_year, 2155
            ):
                raise ValueError

        except ValueError:
            errors["NamXuatBan"] = (
                f"Năm xuất bản phải từ 1901 "
                f"đến {min(current_year, 2155)}."
            )

    # 5. Kiểm tra nhà xuất bản
    if len(book["NhaXuatBan"]) > 150:
        errors["NhaXuatBan"] = (
            "Nhà xuất bản không quá 150 ký tự."
        )

    # 6. Kiểm tra lần tái bản
    try:
        edition = int(book["LanTaiBan"])

        if not 0 <= edition <= 2147483647:
            raise ValueError

    except ValueError:
        errors["LanTaiBan"] = (
            "Lần tái bản phải là số nguyên không âm "
            "và nằm trong phạm vi INT."
        )

    # 7. Kiểm tra độ dài mô tả
    if len(book["MoTa"].encode("utf-8")) > 65535:
        errors["MoTa"] = "Nội dung mô tả quá dài."

    # 8. Kiểm tra thể loại
    cursor.execute("""
        SELECT MaTheLoai
        FROM THELOAI
        WHERE MaTheLoai = %s
    """, (book["MaTheLoai"],))

    if cursor.fetchone() is None:
        errors["MaTheLoai"] = (
            "Vui lòng chọn thể loại hợp lệ."
        )

    # 9. Kiểm tra danh sách tác giả
    if not selected_authors:

        errors["MaTacGia"] = (
            "Phải chọn ít nhất một tác giả."
        )

    else:

        placeholders = ", ".join(
            ["%s"] * len(selected_authors)
        )

        sql = f"""
            SELECT COUNT(*) AS Total
            FROM TACGIA
            WHERE MaTacGia IN ({placeholders})
        """

        cursor.execute(
            sql,
            tuple(selected_authors)
        )

        total = cursor.fetchone()["Total"]

        if total != len(selected_authors):
            errors["MaTacGia"] = (
                "Danh sách tác giả không hợp lệ."
            )

    # 10. Kiểm tra trùng mã sách
    if not is_edit and "MaSach" not in errors:

        cursor.execute("""
            SELECT MaSach
            FROM SACH
            WHERE MaSach = %s
        """, (book["MaSach"],))

        if cursor.fetchone() is not None:
            errors["MaSach"] = (
                "Mã sách đã tồn tại."
            )

    # 11. Kiểm tra trùng ISBN
    if isbn and "ISBN" not in errors:

        sql = """
            SELECT MaSach
            FROM SACH
            WHERE ISBN = %s
        """

        params = [isbn]

        if is_edit:
            sql += " AND MaSach <> %s"
            params.append(book["MaSach"])

        cursor.execute(sql, tuple(params))

        if cursor.fetchone() is not None:
            errors["ISBN"] = (
                "ISBN đã được sử dụng."
            )

    return errors


def book_values(book):

    return (
        book["TenSach"],
        book["ISBN"] or None,

        int(book["NamXuatBan"])
        if book["NamXuatBan"] else None,

        book["NhaXuatBan"] or None,

        int(book["LanTaiBan"]),

        book["MoTa"] or None,

        book["MaTheLoai"]
    )





@sach_bp.route("/")
def index():

    keyword = request.args.get(
        "q", ""
    ).strip()[:255]

    category = request.args.get(
        "category", ""
    ).strip()

    page = request.args.get(
        "page", 1, type=int
    )

    page = max(1, page)

    conditions = ["1 = 1"]
    params = []

    # Tìm kiếm
    if keyword:

        pattern = f"%{keyword}%"

        conditions.append("""
            (
                s.MaSach LIKE %s
                OR s.TenSach LIKE %s
                OR s.ISBN LIKE %s

                OR EXISTS (
                    SELECT 1
                    FROM SACH_TACGIA stg
                    INNER JOIN TACGIA tg
                        ON stg.MaTacGia = tg.MaTacGia
                    WHERE stg.MaSach = s.MaSach
                      AND tg.TenTacGia LIKE %s
                )
            )
        """)

        params.extend([pattern] * 4)

    # Lọc theo thể loại
    if category:

        conditions.append(
            "s.MaTheLoai = %s"
        )

        params.append(category)

    where_sql = " AND ".join(conditions)

    try:

        with db_session() as (connection, cursor):

            # Đếm tổng số bản ghi phù hợp
            count_sql = f"""
                SELECT COUNT(*) AS Total
                FROM SACH s
                WHERE {where_sql}
            """

            cursor.execute(
                count_sql,
                tuple(params)
            )

            total = cursor.fetchone()["Total"]

            total_pages = max(
                1,
                math.ceil(total / PAGE_SIZE)
            )

            page = min(page, total_pages)

            offset = (page - 1) * PAGE_SIZE

            # Lấy dữ liệu của trang hiện tại
            sql = f"""
                SELECT
                    s.MaSach,
                    s.TenSach,
                    s.ISBN,
                    s.NamXuatBan,
                    s.NhaXuatBan,
                    tl.TenTheLoai,

                    COALESCE(
                        tg.DanhSachTacGia, ''
                    ) AS DanhSachTacGia,

                    COALESCE(
                        cs.SoCuonSach, 0
                    ) AS SoCuonSach

                FROM SACH s

                INNER JOIN THELOAI tl
                    ON s.MaTheLoai = tl.MaTheLoai

                LEFT JOIN (
                    SELECT
                        stg.MaSach,

                        GROUP_CONCAT(
                            t.TenTacGia
                            ORDER BY t.TenTacGia
                            SEPARATOR ', '
                        ) AS DanhSachTacGia

                    FROM SACH_TACGIA stg

                    INNER JOIN TACGIA t
                        ON stg.MaTacGia = t.MaTacGia

                    GROUP BY stg.MaSach

                ) tg ON s.MaSach = tg.MaSach

                LEFT JOIN (
                    SELECT
                        MaSach,
                        COUNT(*) AS SoCuonSach

                    FROM CUONSACH

                    GROUP BY MaSach

                ) cs ON s.MaSach = cs.MaSach

                WHERE {where_sql}

                ORDER BY s.MaSach ASC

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

            books = cursor.fetchall()

            categories = get_categories(cursor)

        return render_template(
            "sach/list.html",
            books=books,
            categories=categories,
            keyword=keyword,
            category=category,
            page=page,
            total_pages=total_pages,
            total=total,
            offset=offset,
            active_menu="sach"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi tai danh sach dau sach"
        )

        abort(503)





@sach_bp.route("/<ma_sach>")
def detail(ma_sach):

    try:

        with db_session() as (connection, cursor):

            cursor.execute("""
                SELECT
                    s.*,
                    tl.TenTheLoai

                FROM SACH s

                INNER JOIN THELOAI tl
                    ON s.MaTheLoai = tl.MaTheLoai

                WHERE s.MaSach = %s

            """, (ma_sach,))

            book = cursor.fetchone()

            if book is None:
                abort(404)

            authors = get_book_authors(
                cursor,
                ma_sach
            )

            cursor.execute("""
                SELECT
                    cs.MaCuonSach,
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

                    END AS TrangThai

                FROM CUONSACH cs

                WHERE cs.MaSach = %s

                ORDER BY cs.MaCuonSach

            """, (ma_sach,))

            copies = cursor.fetchall()

        return render_template(
            "sach/detail.html",
            book=book,
            authors=authors,
            copies=copies,
            active_menu="sach"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi xem chi tiet dau sach"
        )

        abort(503)





#Thêm đầu sách
@sach_bp.route("/add", methods=["GET", "POST"])
def add():

    book = {
        "MaSach": "",
        "TenSach": "",
        "ISBN": "",
        "NamXuatBan": "",
        "NhaXuatBan": "",
        "LanTaiBan": "0",
        "MoTa": "",
        "MaTheLoai": ""
    }

    selected_authors = []

    try:

        with db_session() as (connection, cursor):

            # Hiển thị biểu mẫu
            if request.method == "GET":

                return render_book_form(
                    cursor,
                    book,
                    selected_authors,
                    mode="add"
                )

            # Bắt đầu Transaction
            connection.start_transaction()

            # Nhận dữ liệu
            book, selected_authors = read_book_form()

            # Kiểm tra dữ liệu
            errors = validate_book(
                cursor,
                book,
                selected_authors
            )

            if errors:

                connection.rollback()

                return render_book_form(
                    cursor,
                    book,
                    selected_authors,
                    mode="add",
                    errors=errors,
                    status=400
                )

            # Thêm đầu sách
            sql = """
                INSERT INTO SACH (
                    MaSach,
                    TenSach,
                    ISBN,
                    NamXuatBan,
                    NhaXuatBan,
                    LanTaiBan,
                    MoTa,
                    MaTheLoai
                )
                VALUES (
                    %s, %s, %s, %s,
                    %s, %s, %s, %s
                )
            """

            cursor.execute(
                sql,
                (book["MaSach"],) + book_values(book)
            )

            # Thêm các liên kết tác giả
            author_rows = [
                (book["MaSach"], ma_tac_gia)
                for ma_tac_gia in selected_authors
            ]

            cursor.executemany("""
                INSERT INTO SACH_TACGIA (
                    MaSach,
                    MaTacGia
                )
                VALUES (%s, %s)
            """, author_rows)

            # Lưu Transaction
            connection.commit()

        flash(
            "Thêm đầu sách thành công!",
            "success"
        )

        return redirect(
            url_for(
                "sach.detail",
                ma_sach=book["MaSach"]
            )
        )

    except mysql.connector.IntegrityError:

        flash(
            "Không thể thêm đầu sách. "
            "Mã sách, ISBN hoặc khóa ngoại không hợp lệ.",
            "danger"
        )

        return redirect(url_for("sach.add"))

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi them dau sach"
        )

        abort(503)



# Update đầu sách
@sach_bp.route(
    "/<ma_sach>/edit",
    methods=["GET", "POST"]
)
def edit(ma_sach):

    try:

        with db_session() as (connection, cursor):

            if request.method == "GET":

                book = get_book(cursor, ma_sach)

                current_authors = get_book_authors(
                    cursor,
                    ma_sach
                )

                selected_authors = [
                    author["MaTacGia"]
                    for author in current_authors
                ]

                return render_book_form(
                    cursor,
                    book,
                    selected_authors,
                    mode="edit"
                )

            # Bắt đầu Transaction
            connection.start_transaction()

            # Kiểm tra và khóa đầu sách
            get_book(
                cursor,
                ma_sach,
                lock=True
            )

            # Nhận dữ liệu mới
            book, selected_authors = read_book_form(
                ma_sach=ma_sach
            )

            errors = validate_book(
                cursor,
                book,
                selected_authors,
                is_edit=True
            )

            if errors:

                connection.rollback()

                return render_book_form(
                    cursor,
                    book,
                    selected_authors,
                    mode="edit",
                    errors=errors,
                    status=400
                )

            # Cập nhật thông tin đầu sách
            cursor.execute("""
                UPDATE SACH
                SET
                    TenSach = %s,
                    ISBN = %s,
                    NamXuatBan = %s,
                    NhaXuatBan = %s,
                    LanTaiBan = %s,
                    MoTa = %s,
                    MaTheLoai = %s

                WHERE MaSach = %s

            """, book_values(book) + (ma_sach,))

            # Xóa liên kết tác giả cũ
            cursor.execute("""
                DELETE FROM SACH_TACGIA
                WHERE MaSach = %s

            """, (ma_sach,))

            # Tạo liên kết tác giả mới
            author_rows = [
                (ma_sach, ma_tac_gia)
                for ma_tac_gia in selected_authors
            ]

            cursor.executemany("""
                INSERT INTO SACH_TACGIA (
                    MaSach,
                    MaTacGia
                )
                VALUES (%s, %s)

            """, author_rows)

            connection.commit()

        flash(
            "Cập nhật đầu sách thành công!",
            "success"
        )

        return redirect(
            url_for(
                "sach.detail",
                ma_sach=ma_sach
            )
        )

    except mysql.connector.IntegrityError:

        flash(
            "Không thể cập nhật. "
            "ISBN hoặc dữ liệu liên kết không hợp lệ.",
            "danger"
        )

        return redirect(
            url_for("sach.edit", ma_sach=ma_sach)
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi cap nhat dau sach"
        )

        abort(503)



# Xoá đầu sách
@sach_bp.route(
    "/<ma_sach>/delete",
    methods=["POST"]
)
def delete(ma_sach):

    try:

        with db_session() as (connection, cursor):

            connection.start_transaction()

            book = get_book(
                cursor,
                ma_sach,
                lock=True
            )

            # Kiểm tra bản sao vật lý
            cursor.execute("""
                SELECT COUNT(*) AS Total
                FROM CUONSACH
                WHERE MaSach = %s

            """, (ma_sach,))

            total_copies = cursor.fetchone()["Total"]

            if total_copies > 0:

                connection.rollback()

                flash(
                    "Không thể xóa đầu sách vì "
                    "vẫn còn cuốn sách vật lý liên quan.",
                    "warning"
                )

                return redirect(
                    url_for("sach.index")
                )

            # Xóa liên kết tác giả trước
            cursor.execute("""
                DELETE FROM SACH_TACGIA
                WHERE MaSach = %s

            """, (ma_sach,))

            # Xóa đầu sách
            cursor.execute("""
                DELETE FROM SACH
                WHERE MaSach = %s

            """, (ma_sach,))

            connection.commit()

        flash(
            f"Đã xóa đầu sách {book['TenSach']}.",
            "success"
        )

        return redirect(
            url_for("sach.index")
        )

    except mysql.connector.IntegrityError:

        flash(
            "Không thể xóa vì đầu sách "
            "đang được dữ liệu khác tham chiếu.",
            "danger"
        )

        return redirect(
            url_for("sach.index")
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi xoa dau sach"
        )

        abort(503)