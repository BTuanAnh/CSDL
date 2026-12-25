
import math
import re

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

theloai_bp = Blueprint(
    "theloai",
    __name__,
    url_prefix="/theloai"
)

PER_PAGE = 10


# =====================================
# 2. ĐÓNG KẾT NỐI DATABASE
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
        "MaTheLoai": request.form.get(
            "MaTheLoai", ""
        ).strip().upper(),

        "TenTheLoai": request.form.get(
            "TenTheLoai", ""
        ).strip(),

        "MoTa": request.form.get(
            "MoTa", ""
        ).strip()
    }


# =====================================
# 4. VALIDATION
# =====================================

def validate_category(data):

    errors = {}

    ma = data["MaTheLoai"]
    ten = data["TenTheLoai"]
    mo_ta = data["MoTa"]

    # Kiểm tra mã thể loại
    if not ma:

        errors["MaTheLoai"] = (
            "Mã thể loại không được để trống."
        )

    elif not re.fullmatch(
        r"[A-Z0-9]{1,10}", ma
    ):

        errors["MaTheLoai"] = (
            "Mã thể loại chỉ gồm chữ cái, "
            "chữ số và tối đa 10 ký tự."
        )

    # Kiểm tra tên thể loại
    if not ten:

        errors["TenTheLoai"] = (
            "Tên thể loại không được để trống."
        )

    elif len(ten) > 100:

        errors["TenTheLoai"] = (
            "Tên thể loại không được "
            "vượt quá 100 ký tự."
        )

    # Kiểm tra mô tả
    if len(mo_ta) > 5000:

        errors["MoTa"] = (
            "Mô tả không được vượt quá "
            "5000 ký tự."
        )

    return errors


# =====================================
# 5. LẤY THỂ LOẠI THEO MÃ
# =====================================

def get_category_by_id(
    cursor,
    ma_theloai,
    for_update=False
):

    sql = """
        SELECT
            MaTheLoai,
            TenTheLoai,
            MoTa
        FROM THELOAI
        WHERE MaTheLoai = %s
    """

    if for_update:
        sql += " FOR UPDATE"

    cursor.execute(
        sql,
        (ma_theloai,)
    )

    return cursor.fetchone()


# =====================================
# 6. KIỂM TRA TRÙNG TÊN
# =====================================

def category_name_exists(
    cursor,
    ten_theloai,
    exclude_id=None
):

    sql = """
        SELECT MaTheLoai
        FROM THELOAI
        WHERE TenTheLoai = %s
    """

    params = [ten_theloai]

    # Khi chỉnh sửa, loại trừ bản ghi hiện tại
    if exclude_id is not None:

        sql += " AND MaTheLoai <> %s"

        params.append(exclude_id)

    cursor.execute(
        sql,
        tuple(params)
    )

    return cursor.fetchone() is not None


# =====================================
# 7. THỐNG KÊ THỂ LOẠI
# =====================================

def get_category_stats(cursor):

    sql = """
        SELECT
            COUNT(*) AS TongTheLoai,

            COUNT(
                CASE WHEN EXISTS (
                    SELECT 1
                    FROM SACH s
                    WHERE s.MaTheLoai = tl.MaTheLoai
                ) THEN 1 END
            ) AS CoDauSach

        FROM THELOAI tl
    """

    cursor.execute(sql)

    stats = cursor.fetchone()

    stats["ChuaCoDauSach"] = (
        stats["TongTheLoai"]
        - stats["CoDauSach"]
    )

    return stats


# =====================================
# 8. DANH SÁCH THỂ LOẠI
# =====================================

@theloai_bp.route("/")
def index():

    connection = None
    cursor = None

    q = request.args.get(
        "q", ""
    ).strip()

    page = request.args.get(
        "page", 1, type=int
    )

    page = max(page, 1)

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        # Thống kê toàn bộ thể loại
        stats = get_category_stats(cursor)

        # Xây dựng điều kiện tìm kiếm
        where_sql = "WHERE 1 = 1"

        params = []

        if q:

            where_sql += """
                AND (
                    tl.MaTheLoai LIKE %s
                    OR tl.TenTheLoai LIKE %s
                    OR tl.MoTa LIKE %s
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
            FROM THELOAI tl
            {where_sql}
        """

        cursor.execute(
            count_sql,
            tuple(params)
        )

        total = cursor.fetchone()["total"]

        # Tính số trang
        total_pages = max(
            1,
            math.ceil(total / PER_PAGE)
        )

        page = min(page, total_pages)

        offset = (page - 1) * PER_PAGE

        # Lấy danh sách thể loại
        sql = f"""
            SELECT
                tl.MaTheLoai,
                tl.TenTheLoai,
                tl.MoTa,

                COUNT(s.MaSach) AS SoDauSach

            FROM THELOAI tl

            LEFT JOIN SACH s
                ON tl.MaTheLoai = s.MaTheLoai

            {where_sql}

            GROUP BY
                tl.MaTheLoai,
                tl.TenTheLoai,
                tl.MoTa

            ORDER BY tl.MaTheLoai ASC

            LIMIT %s OFFSET %s
        """

        cursor.execute(
            sql,
            tuple(
                params + [PER_PAGE, offset]
            )
        )

        categories = cursor.fetchall()

        return render_template(
            "theloai/index.html",
            categories=categories,
            stats=stats,
            q=q,
            page=page,
            per_page=PER_PAGE,
            total=total,
            total_pages=total_pages,
            error_message=None,
            active_menu="the-loai"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi truy van danh sach the loai"
        )

        return render_template(
            "theloai/index.html",
            categories=[],
            stats=None,
            q=q,
            page=1,
            per_page=PER_PAGE,
            total=0,
            total_pages=1,
            error_message=(
                "Không thể tải danh sách thể loại. "
                "Vui lòng kiểm tra kết nối MySQL."
            ),
            active_menu="the-loai"
        ), 503

    finally:

        close_db(cursor, connection)


# =====================================
# 9. THÊM THỂ LOẠI
# =====================================

@theloai_bp.route(
    "/add",
    methods=["GET", "POST"]
)
def add():

    data = {
        "MaTheLoai": "",
        "TenTheLoai": "",
        "MoTa": ""
    }

    errors = {}

    if request.method == "POST":

        data = get_form_data()

        errors = validate_category(data)

        if not errors:

            connection = None
            cursor = None

            try:

                connection = get_db_connection()

                connection.start_transaction()

                cursor = connection.cursor(
                    dictionary=True
                )

                # Kiểm tra trùng mã
                existing = get_category_by_id(
                    cursor,
                    data["MaTheLoai"]
                )

                if existing:

                    errors["MaTheLoai"] = (
                        "Mã thể loại đã tồn tại."
                    )

                # Kiểm tra trùng tên
                if category_name_exists(
                    cursor,
                    data["TenTheLoai"]
                ):

                    errors["TenTheLoai"] = (
                        "Tên thể loại đã tồn tại."
                    )

                if errors:

                    connection.rollback()

                else:

                    sql = """
                        INSERT INTO THELOAI (
                            MaTheLoai,
                            TenTheLoai,
                            MoTa
                        )
                        VALUES (%s, %s, %s)
                    """

                    params = (
                        data["MaTheLoai"],
                        data["TenTheLoai"],
                        data["MoTa"] or None
                    )

                    cursor.execute(sql, params)

                    connection.commit()

                    flash(
                        "Thêm thể loại thành công!",
                        "success"
                    )

                    return redirect(
                        url_for("theloai.index")
                    )

            except mysql.connector.Error as e:

                if connection is not None:
                    connection.rollback()

                if e.errno == 1062:

                    flash(
                        "Mã hoặc tên thể loại "
                        "đã tồn tại.",
                        "warning"
                    )

                else:

                    current_app.logger.exception(
                        "Loi them the loai"
                    )

                    flash(
                        "Không thể thêm thể loại.",
                        "danger"
                    )

            finally:

                close_db(cursor, connection)

    return render_template(
        "theloai/form.html",
        category=data,
        errors=errors,
        is_edit=False,
        active_menu="the-loai"
    )


# =====================================
# 10. SỬA THỂ LOẠI
# =====================================

@theloai_bp.route(
    "/edit/<ma_theloai>",
    methods=["GET", "POST"]
)
def edit(ma_theloai):

    connection = None
    cursor = None

    errors = {}

    data = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        if request.method == "POST":

            connection.start_transaction()

        # Lấy thể loại hiện tại
        category = get_category_by_id(
            cursor,
            ma_theloai,
            for_update=(
                request.method == "POST"
            )
        )

        if category is None:

            if request.method == "POST":
                connection.rollback()

            abort(404)

        data = category

        if request.method == "POST":

            data = get_form_data()

            # Không cho phép sửa khóa chính
            data["MaTheLoai"] = (
                category["MaTheLoai"]
            )

            errors = validate_category(data)

            # Kiểm tra tên trùng với thể loại khác
            if not errors.get("TenTheLoai"):

                if category_name_exists(
                    cursor,
                    data["TenTheLoai"],
                    exclude_id=data["MaTheLoai"]
                ):

                    errors["TenTheLoai"] = (
                        "Tên thể loại đã tồn tại."
                    )

            if not errors:

                sql = """
                    UPDATE THELOAI
                    SET
                        TenTheLoai = %s,
                        MoTa = %s
                    WHERE MaTheLoai = %s
                """

                params = (
                    data["TenTheLoai"],
                    data["MoTa"] or None,
                    data["MaTheLoai"]
                )

                cursor.execute(sql, params)

                connection.commit()

                flash(
                    "Cập nhật thể loại thành công!",
                    "success"
                )

                return redirect(
                    url_for(
                        "theloai.detail",
                        ma_theloai=data["MaTheLoai"]
                    )
                )

            connection.rollback()

        return render_template(
            "theloai/form.html",
            category=data,
            errors=errors,
            is_edit=True,
            active_menu="the-loai"
        )

    except mysql.connector.Error as e:

        if connection is not None:
            connection.rollback()

        if e.errno == 1062 and data is not None:

            errors["TenTheLoai"] = (
                "Tên thể loại đã tồn tại."
            )

            return render_template(
                "theloai/form.html",
                category=data,
                errors=errors,
                is_edit=True,
                active_menu="the-loai"
            )

        current_app.logger.exception(
            "Loi cap nhat the loai"
        )

        flash(
            "Không thể cập nhật thể loại.",
            "danger"
        )

        return redirect(
            url_for("theloai.index")
        )

    finally:

        close_db(cursor, connection)


# =====================================
# 11. XEM CHI TIẾT THỂ LOẠI
# =====================================

@theloai_bp.route(
    "/detail/<ma_theloai>"
)
def detail(ma_theloai):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        category = get_category_by_id(
            cursor,
            ma_theloai
        )

        if category is None:

            abort(404)

        # Lấy danh sách đầu sách
        sql = """
            SELECT
                s.MaSach,
                s.TenSach,
                s.ISBN,
                s.NamXuatBan,
                s.NhaXuatBan,

                (
                    SELECT COUNT(*)
                    FROM CUONSACH cs
                    WHERE cs.MaSach = s.MaSach
                ) AS SoCuonSach

            FROM SACH s

            WHERE s.MaTheLoai = %s

            ORDER BY s.MaSach ASC
        """

        cursor.execute(
            sql,
            (ma_theloai,)
        )

        books = cursor.fetchall()

        # Tính tổng số cuốn sách vật lý
        total_copies = sum(
            book["SoCuonSach"]
            for book in books
        )

        return render_template(
            "theloai/detail.html",
            category=category,
            books=books,
            total_copies=total_copies,
            active_menu="the-loai"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi truy van chi tiet the loai"
        )

        flash(
            "Không thể tải thông tin thể loại.",
            "danger"
        )

        return redirect(
            url_for("theloai.index")
        )

    finally:

        close_db(cursor, connection)


# =====================================
# 12. XÓA THỂ LOẠI
# =====================================

@theloai_bp.route(
    "/delete/<ma_theloai>",
    methods=["POST"]
)
def delete(ma_theloai):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        connection.start_transaction()

        cursor = connection.cursor(
            dictionary=True
        )

        # Kiểm tra và khóa bản ghi
        category = get_category_by_id(
            cursor,
            ma_theloai,
            for_update=True
        )

        if category is None:

            connection.rollback()

            flash(
                "Thể loại không tồn tại.",
                "warning"
            )

            return redirect(
                url_for("theloai.index")
            )

        # Kiểm tra đầu sách liên kết
        cursor.execute(
            """
                SELECT COUNT(*) AS SoDauSach
                FROM SACH
                WHERE MaTheLoai = %s
            """,
            (ma_theloai,)
        )

        count = cursor.fetchone()["SoDauSach"]

        if count > 0:

            connection.rollback()

            flash(
                f"Không thể xóa thể loại vì "
                f"đang có {count} đầu sách liên kết.",
                "warning"
            )

            return redirect(
                url_for("theloai.index")
            )

        # Thực hiện xóa
        cursor.execute(
            """
                DELETE FROM THELOAI
                WHERE MaTheLoai = %s
            """,
            (ma_theloai,)
        )

        connection.commit()

        flash(
            "Xóa thể loại thành công!",
            "success"
        )

    except mysql.connector.Error as e:

        if connection is not None:
            connection.rollback()

        if e.errno == 1451:

            flash(
                "Không thể xóa thể loại vì "
                "đang có đầu sách liên kết.",
                "warning"
            )

        else:

            current_app.logger.exception(
                "Loi xoa the loai"
            )

            flash(
                "Xảy ra lỗi khi xóa thể loại.",
                "danger"
            )

    finally:

        close_db(cursor, connection)

    return redirect(
        url_for("theloai.index")
    )
