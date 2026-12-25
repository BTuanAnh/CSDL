
import math
import re

from datetime import date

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

import mysql.connector

from database import get_db_connection


# =====================================
# 1. KHỞI TẠO BLUEPRINT
# =====================================

tacgia_bp = Blueprint(
    "tacgia",
    __name__,
    url_prefix="/tacgia"
)

PER_PAGE = 10


# =====================================
# 2. HÀM ĐÓNG KẾT NỐI
# =====================================

def close_db(cursor, connection):

    if cursor is not None:
        cursor.close()

    if connection is not None:
        connection.close()


# =====================================
# 3. LẤY DỮ LIỆU TỪ FORM
# =====================================

def get_form_data():

    return {
        "MaTacGia": request.form.get(
            "MaTacGia", ""
        ).strip().upper(),

        "TenTacGia": request.form.get(
            "TenTacGia", ""
        ).strip(),

        "NgaySinh": request.form.get(
            "NgaySinh", ""
        ).strip(),

        "QuocTich": request.form.get(
            "QuocTich", ""
        ).strip(),

        "MoTa": request.form.get(
            "MoTa", ""
        ).strip()
    }


# =====================================
# 4. VALIDATION
# =====================================

def validate_author(data):

    errors = {}

    ma = data["MaTacGia"]
    ten = data["TenTacGia"]
    ngay_sinh = data["NgaySinh"]
    quoc_tich = data["QuocTich"]
    mo_ta = data["MoTa"]

    # Kiểm tra mã tác giả
    if not ma:

        errors["MaTacGia"] = (
            "Mã tác giả không được để trống."
        )

    elif not re.fullmatch(
        r"[A-Z0-9]{1,10}", ma
    ):

        errors["MaTacGia"] = (
            "Mã tác giả chỉ gồm chữ cái, "
            "chữ số và tối đa 10 ký tự."
        )

    # Kiểm tra tên tác giả
    if not ten:

        errors["TenTacGia"] = (
            "Tên tác giả không được để trống."
        )

    elif len(ten) > 100:

        errors["TenTacGia"] = (
            "Tên tác giả không được vượt quá 100 ký tự."
        )

    # Kiểm tra ngày sinh
    if ngay_sinh:

        try:

            birth_date = date.fromisoformat(
                ngay_sinh
            )

            if birth_date > date.today():

                errors["NgaySinh"] = (
                    "Ngày sinh không được lớn hơn "
                    "ngày hiện tại."
                )

            elif birth_date.year < 1000:

                errors["NgaySinh"] = (
                    "Năm sinh phải từ năm 1000 trở đi."
                )

        except ValueError:

            errors["NgaySinh"] = (
                "Ngày sinh không hợp lệ."
            )

    # Kiểm tra quốc tịch
    if len(quoc_tich) > 100:

        errors["QuocTich"] = (
            "Quốc tịch không được vượt quá 100 ký tự."
        )

    # Kiểm tra mô tả
    if len(mo_ta) > 5000:

        errors["MoTa"] = (
            "Mô tả không được vượt quá 5000 ký tự."
        )

    return errors


# =====================================
# 5. LẤY TÁC GIẢ THEO MÃ
# =====================================

def get_author_by_id(cursor, ma_tacgia):

    sql = """
        SELECT
            MaTacGia,
            TenTacGia,
            NgaySinh,
            QuocTich,
            MoTa
        FROM TACGIA
        WHERE MaTacGia = %s
    """

    cursor.execute(sql, (ma_tacgia,))

    return cursor.fetchone()


# =====================================
# 6. THỐNG KÊ TÁC GIẢ
# =====================================

def get_author_stats(cursor):

    sql = """
        SELECT
            COUNT(*) AS TongTacGia,

            COUNT(
                CASE WHEN EXISTS (
                    SELECT 1
                    FROM SACH_TACGIA stg
                    WHERE stg.MaTacGia = tg.MaTacGia
                ) THEN 1 END
            ) AS CoDauSach

        FROM TACGIA tg
    """

    cursor.execute(sql)

    stats = cursor.fetchone()

    stats["ChuaCoDauSach"] = (
        stats["TongTacGia"]
        - stats["CoDauSach"]
    )

    return stats


# =====================================
# 7. DANH SÁCH TÁC GIẢ
# =====================================

@tacgia_bp.route("/")
def index():

    connection = None
    cursor = None

    q = request.args.get("q", "").strip()

    page = request.args.get(
        "page", 1, type=int
    )

    page = max(page, 1)

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        # Thống kê toàn bộ tác giả
        stats = get_author_stats(cursor)

        # Xây dựng điều kiện tìm kiếm
        where_sql = "WHERE 1 = 1"

        params = []

        if q:

            where_sql += """
                AND (
                    tg.MaTacGia LIKE %s
                    OR tg.TenTacGia LIKE %s
                    OR tg.QuocTich LIKE %s
                )
            """

            keyword = f"%{q}%"

            params.extend([
                keyword,
                keyword,
                keyword
            ])

        # Đếm số bản ghi phù hợp
        count_sql = f"""
            SELECT COUNT(*) AS total
            FROM TACGIA tg
            {where_sql}
        """

        cursor.execute(
            count_sql,
            tuple(params)
        )

        total = cursor.fetchone()["total"]

        # Tính tổng số trang
        total_pages = max(
            1,
            math.ceil(total / PER_PAGE)
        )

        page = min(page, total_pages)

        offset = (page - 1) * PER_PAGE

        # Lấy danh sách tác giả
        sql = f"""
            SELECT
                tg.MaTacGia,
                tg.TenTacGia,
                tg.NgaySinh,
                tg.QuocTich,
                tg.MoTa,

                COUNT(stg.MaSach) AS SoDauSach

            FROM TACGIA tg

            LEFT JOIN SACH_TACGIA stg
                ON tg.MaTacGia = stg.MaTacGia

            {where_sql}

            GROUP BY
                tg.MaTacGia,
                tg.TenTacGia,
                tg.NgaySinh,
                tg.QuocTich,
                tg.MoTa

            ORDER BY tg.MaTacGia ASC

            LIMIT %s OFFSET %s
        """

        cursor.execute(
            sql,
            tuple(params + [PER_PAGE, offset])
        )

        authors = cursor.fetchall()

        return render_template(
            "tacgia/index.html",
            authors=authors,
            stats=stats,
            q=q,
            page=page,
            per_page=PER_PAGE,
            total=total,
            total_pages=total_pages,
            error_message=None,
            active_menu="tac-gia"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi truy van danh sach tac gia"
        )

        return render_template(
            "tacgia/index.html",
            authors=[],
            stats=None,
            q=q,
            page=1,
            per_page=PER_PAGE,
            total=0,
            total_pages=1,
            error_message=(
                "Không thể tải danh sách tác giả. "
                "Vui lòng kiểm tra kết nối MySQL."
            ),
            active_menu="tac-gia"
        ), 503

    finally:

        close_db(cursor, connection)


# =====================================
# 8. THÊM TÁC GIẢ
# =====================================

@tacgia_bp.route(
    "/add",
    methods=["GET", "POST"]
)
def add():

    data = {
        "MaTacGia": "",
        "TenTacGia": "",
        "NgaySinh": "",
        "QuocTich": "",
        "MoTa": ""
    }

    errors = {}

    if request.method == "POST":

        data = get_form_data()

        errors = validate_author(data)

        if not errors:

            connection = None
            cursor = None

            try:

                connection = get_db_connection()

                connection.start_transaction()

                cursor = connection.cursor(
                    dictionary=True
                )

                # Kiểm tra trùng mã tác giả
                existing = get_author_by_id(
                    cursor,
                    data["MaTacGia"]
                )

                if existing:

                    errors["MaTacGia"] = (
                        "Mã tác giả đã tồn tại."
                    )

                    connection.rollback()

                else:

                    sql = """
                        INSERT INTO TACGIA (
                            MaTacGia,
                            TenTacGia,
                            NgaySinh,
                            QuocTich,
                            MoTa
                        )
                        VALUES (%s, %s, %s, %s, %s)
                    """

                    params = (
                        data["MaTacGia"],
                        data["TenTacGia"],
                        data["NgaySinh"] or None,
                        data["QuocTich"] or None,
                        data["MoTa"] or None
                    )

                    cursor.execute(sql, params)

                    connection.commit()

                    flash(
                        "Thêm tác giả thành công!",
                        "success"
                    )

                    return redirect(
                        url_for("tacgia.index")
                    )

            except mysql.connector.Error as e:

                if connection is not None:
                    connection.rollback()

                if e.errno == 1062:

                    errors["MaTacGia"] = (
                        "Mã tác giả đã tồn tại."
                    )

                else:

                    current_app.logger.exception(
                        "Loi them tac gia"
                    )

                    flash(
                        "Không thể thêm tác giả.",
                        "danger"
                    )

            finally:

                close_db(cursor, connection)

    return render_template(
        "tacgia/form.html",
        author=data,
        errors=errors,
        is_edit=False,
        today=date.today().isoformat(),
        active_menu="tac-gia"
    )


# =====================================
# 9. SỬA TÁC GIẢ
# =====================================

@tacgia_bp.route(
    "/edit/<ma_tacgia>",
    methods=["GET", "POST"]
)
def edit(ma_tacgia):

    connection = None
    cursor = None

    errors = {}

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        if request.method == "POST":

            connection.start_transaction()

        # Lấy thông tin tác giả
        author = get_author_by_id(
            cursor,
            ma_tacgia
        )

        if author is None:

            abort(404)

        data = author

        if request.method == "POST":

            data = get_form_data()

            # Không cho phép thay đổi khóa chính
            data["MaTacGia"] = author["MaTacGia"]

            errors = validate_author(data)

            if not errors:

                sql = """
                    UPDATE TACGIA
                    SET
                        TenTacGia = %s,
                        NgaySinh = %s,
                        QuocTich = %s,
                        MoTa = %s
                    WHERE MaTacGia = %s
                """

                params = (
                    data["TenTacGia"],
                    data["NgaySinh"] or None,
                    data["QuocTich"] or None,
                    data["MoTa"] or None,
                    data["MaTacGia"]
                )

                cursor.execute(sql, params)

                connection.commit()

                flash(
                    "Cập nhật tác giả thành công!",
                    "success"
                )

                return redirect(
                    url_for(
                        "tacgia.detail",
                        ma_tacgia=author["MaTacGia"]
                    )
                )

            connection.rollback()

        return render_template(
            "tacgia/form.html",
            author=data,
            errors=errors,
            is_edit=True,
            today=date.today().isoformat(),
            active_menu="tac-gia"
        )

    except mysql.connector.Error:

        if connection is not None:
            connection.rollback()

        current_app.logger.exception(
            "Loi cap nhat tac gia"
        )

        flash(
            "Không thể cập nhật tác giả.",
            "danger"
        )

        return redirect(
            url_for("tacgia.index")
        )

    finally:

        close_db(cursor, connection)


# =====================================
# 10. XEM CHI TIẾT TÁC GIẢ
# =====================================

@tacgia_bp.route("/detail/<ma_tacgia>")
def detail(ma_tacgia):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        author = get_author_by_id(
            cursor,
            ma_tacgia
        )

        if author is None:

            abort(404)

        # Lấy danh sách đầu sách liên quan
        sql = """
            SELECT
                s.MaSach,
                s.TenSach,
                s.ISBN,
                s.NamXuatBan,
                s.NhaXuatBan,
                tl.TenTheLoai

            FROM SACH_TACGIA stg

            INNER JOIN SACH s
                ON stg.MaSach = s.MaSach

            INNER JOIN THELOAI tl
                ON s.MaTheLoai = tl.MaTheLoai

            WHERE stg.MaTacGia = %s

            ORDER BY s.MaSach ASC
        """

        cursor.execute(
            sql,
            (ma_tacgia,)
        )

        books = cursor.fetchall()

        return render_template(
            "tacgia/detail.html",
            author=author,
            books=books,
            active_menu="tac-gia"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi truy van chi tiet tac gia"
        )

        flash(
            "Không thể tải thông tin tác giả.",
            "danger"
        )

        return redirect(
            url_for("tacgia.index")
        )

    finally:

        close_db(cursor, connection)


# =====================================
# 11. XÓA TÁC GIẢ
# =====================================

@tacgia_bp.route(
    "/delete/<ma_tacgia>",
    methods=["POST"]
)
def delete(ma_tacgia):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        connection.start_transaction()

        cursor = connection.cursor(
            dictionary=True
        )

        # Kiểm tra tồn tại và khóa bản ghi
        cursor.execute(
            """
                SELECT MaTacGia
                FROM TACGIA
                WHERE MaTacGia = %s
                FOR UPDATE
            """,
            (ma_tacgia,)
        )

        author = cursor.fetchone()

        if author is None:

            connection.rollback()

            flash(
                "Tác giả không tồn tại.",
                "warning"
            )

            return redirect(
                url_for("tacgia.index")
            )

        # Kiểm tra đầu sách liên kết
        cursor.execute(
            """
                SELECT COUNT(*) AS SoDauSach
                FROM SACH_TACGIA
                WHERE MaTacGia = %s
            """,
            (ma_tacgia,)
        )

        count = cursor.fetchone()["SoDauSach"]

        if count > 0:

            connection.rollback()

            flash(
                f"Không thể xóa tác giả vì đang "
                f"liên kết với {count} đầu sách.",
                "warning"
            )

            return redirect(
                url_for("tacgia.index")
            )

        # Thực hiện xóa
        cursor.execute(
            """
                DELETE FROM TACGIA
                WHERE MaTacGia = %s
            """,
            (ma_tacgia,)
        )

        connection.commit()

        flash(
            "Xóa tác giả thành công!",
            "success"
        )

    except mysql.connector.Error as e:

        if connection is not None:
            connection.rollback()

        if e.errno == 1451:

            flash(
                "Không thể xóa tác giả vì "
                "đang có dữ liệu liên kết.",
                "warning"
            )

        else:

            current_app.logger.exception(
                "Loi xoa tac gia"
            )

            flash(
                "Xảy ra lỗi khi xóa tác giả.",
                "danger"
            )

    finally:

        close_db(cursor, connection)

    return redirect(
        url_for("tacgia.index")
    )
