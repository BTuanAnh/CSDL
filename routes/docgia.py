import re
import math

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

from mysql.connector import Error
from database import get_db_connection


docgia_bp = Blueprint(
    'docgia',
    __name__,
    url_prefix='/docgia'
)

PAGE_SIZE = 5

GIOI_TINH = ('Nam', 'Nu', 'Khac')


def validate_docgia(form, is_edit=False):
    data = {
        'MaDocGia': form.get('MaDocGia', '').strip().upper(),
        'HoTen': form.get('HoTen', '').strip(),
        'NgaySinh': form.get('NgaySinh', '').strip() or None,
        'GioiTinh': form.get('GioiTinh', '').strip() or None,
        'SoDienThoai': form.get('SoDienThoai', '').strip() or None,
        'Email': form.get('Email', '').strip().lower() or None,
        'DiaChi': form.get('DiaChi', '').strip() or None
    }

    errors = []

    # Kiểm tra mã độc giả
    if not is_edit:
        if not re.fullmatch(r'DG[0-9]{3,8}', data['MaDocGia']):
            errors.append(
                'Mã độc giả phải có dạng DG001.'
            )

    # Kiểm tra họ tên
    if not data['HoTen']:
        errors.append('Họ tên không được để trống.')
    elif len(data['HoTen']) > 100:
        errors.append('Họ tên không được vượt quá 100 ký tự.')

    # Kiểm tra ngày sinh
    if data['NgaySinh']:
        try:
            ngay_sinh = date.fromisoformat(data['NgaySinh'])

            if ngay_sinh > date.today():
                errors.append(
                    'Ngày sinh không được lớn hơn ngày hiện tại.'
                )

        except ValueError:
            errors.append('Ngày sinh không hợp lệ.')

    # Kiểm tra giới tính
    if data['GioiTinh'] and data['GioiTinh'] not in GIOI_TINH:
        errors.append('Giới tính không hợp lệ.')

    # Kiểm tra số điện thoại
    if data['SoDienThoai']:
        if not re.fullmatch(r'0[0-9]{9}', data['SoDienThoai']):
            errors.append(
                'Số điện thoại phải gồm 10 chữ số và bắt đầu bằng 0.'
            )

    # Kiểm tra email
    if data['Email']:
        if len(data['Email']) > 100:
            errors.append('Email không được vượt quá 100 ký tự.')

        elif not re.fullmatch(
            r'[^@\s]+@[^@\s]+\.[^@\s]+',
            data['Email']
        ):
            errors.append('Email không đúng định dạng.')

    # Kiểm tra địa chỉ
    if data['DiaChi'] and len(data['DiaChi']) > 255:
        errors.append('Địa chỉ không được vượt quá 255 ký tự.')

    return data, errors

# Danh sách, tìm kiếm, lọc và phân trang
@docgia_bp.route('/')
def index():
    q = request.args.get('q', '').strip()
    gioitinh = request.args.get('gioitinh', '').strip()

    page = request.args.get('page', 1, type=int)
    page = max(page, 1)

    if gioitinh not in GIOI_TINH:
        gioitinh = ''

    conditions = []
    params = []

    # Điều kiện tìm kiếm
    if q:
        conditions.append("""
            (
                dg.MaDocGia LIKE %s
                OR dg.HoTen LIKE %s
                OR dg.Email LIKE %s
                OR dg.SoDienThoai LIKE %s
            )
        """)

        keyword = f'%{q}%'

        params.extend([
            keyword,
            keyword,
            keyword,
            keyword
        ])

    # Điều kiện lọc giới tính
    if gioitinh:
        conditions.append('dg.GioiTinh = %s')
        params.append(gioitinh)

    where_sql = ''

    if conditions:
        where_sql = 'WHERE ' + ' AND '.join(conditions)

    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    try:
        # Đếm tổng số độc giả phù hợp
        count_sql = f"""
            SELECT COUNT(*) AS Total
            FROM DOCGIA dg
            {where_sql}
        """

        cursor.execute(count_sql, tuple(params))

        total = cursor.fetchone()['Total']

        total_pages = max(
            1,
            math.ceil(total / PAGE_SIZE)
        )

        page = min(page, total_pages)

        offset = (page - 1) * PAGE_SIZE

        # Truy vấn danh sách độc giả
        sql = f"""
            SELECT
                dg.*,
                COALESCE(st.SoPhieuMuon, 0) AS SoPhieuMuon,
                COALESCE(st.SoDangMuon, 0) AS SoDangMuon,
                COALESCE(st.SoQuaHan, 0) AS SoQuaHan
            FROM DOCGIA dg

            LEFT JOIN (
                SELECT
                    pm.MaDocGia,

                    COUNT(DISTINCT pm.MaPhieu)
                        AS SoPhieuMuon,

                    SUM(
                        CASE
                            WHEN ct.MaChiTiet IS NOT NULL
                                 AND ct.NgayTra IS NULL
                            THEN 1
                            ELSE 0
                        END
                    ) AS SoDangMuon,

                    SUM(
                        CASE
                            WHEN ct.MaChiTiet IS NOT NULL
                                 AND ct.NgayTra IS NULL
                                 AND pm.HanTra < CURDATE()
                            THEN 1
                            ELSE 0
                        END
                    ) AS SoQuaHan

                FROM PHIEUMUON pm

                LEFT JOIN CHITIETMUON ct
                    ON pm.MaPhieu = ct.MaPhieu

                GROUP BY pm.MaDocGia

            ) st ON dg.MaDocGia = st.MaDocGia

            {where_sql}

            ORDER BY dg.MaDocGia ASC

            LIMIT %s OFFSET %s
        """

        query_params = params + [PAGE_SIZE, offset]

        cursor.execute(sql, tuple(query_params))

        docgias = cursor.fetchall()

        # Thống kê tổng quan
        cursor.execute("""
            SELECT
                COUNT(*) AS TongDocGia,

                (
                    SELECT COUNT(DISTINCT pm.MaDocGia)
                    FROM PHIEUMUON pm
                    JOIN CHITIETMUON ct
                        ON pm.MaPhieu = ct.MaPhieu
                    WHERE ct.NgayTra IS NULL
                ) AS DocGiaDangMuon,

                (
                    SELECT COUNT(DISTINCT pm.MaDocGia)
                    FROM PHIEUMUON pm
                    JOIN CHITIETMUON ct
                        ON pm.MaPhieu = ct.MaPhieu
                    WHERE ct.NgayTra IS NULL
                        AND pm.HanTra < CURDATE()
                ) AS DocGiaQuaHan

            FROM DOCGIA
        """)

        stats = cursor.fetchone()

        return render_template(
            'docgia/index.html',
            docgias=docgias,
            stats=stats,
            q=q,
            gioitinh=gioitinh,
            page=page,
            total=total,
            total_pages=total_pages,
            page_size=PAGE_SIZE
        )

    finally:
        cursor.close()
        conn.close()



#Thêm độc giả
@docgia_bp.route('/add', methods=['GET', 'POST'])
def add():
    if request.method == 'GET':
        return render_template(
            'docgia/form.html',
            docgia={},
            is_edit=False,
            today=date.today().isoformat()
        )

    data, errors = validate_docgia(request.form)

    # Kiểm tra dữ liệu đầu vào
    if errors:
        for error in errors:
            flash(error, 'danger')

        return render_template(
            'docgia/form.html',
            docgia=data,
            is_edit=False,
            today=date.today().isoformat()
        )

    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    try:
        conn.start_transaction()

        # Kiểm tra trùng mã độc giả
        cursor.execute("""
            SELECT MaDocGia
            FROM DOCGIA
            WHERE MaDocGia = %s
        """, (data['MaDocGia'],))

        if cursor.fetchone():
            raise ValueError('Mã độc giả đã tồn tại.')

        # Kiểm tra trùng email
        if data['Email']:
            cursor.execute("""
                SELECT MaDocGia
                FROM DOCGIA
                WHERE Email = %s
            """, (data['Email'],))

            if cursor.fetchone():
                raise ValueError('Email đã được sử dụng.')

        # Thêm độc giả
        sql = """
            INSERT INTO DOCGIA (
                MaDocGia,
                HoTen,
                NgaySinh,
                GioiTinh,
                SoDienThoai,
                Email,
                DiaChi
            )
            VALUES (%s, %s, %s, %s, %s, %s, %s)
        """

        cursor.execute(sql, (
            data['MaDocGia'],
            data['HoTen'],
            data['NgaySinh'],
            data['GioiTinh'],
            data['SoDienThoai'],
            data['Email'],
            data['DiaChi']
        ))

        conn.commit()

        flash('Thêm độc giả thành công!', 'success')

        return redirect(url_for('docgia.index'))

    except ValueError as e:
        conn.rollback()
        flash(str(e), 'danger')

    except Error as e:
        conn.rollback()

        if e.errno == 1062:
            flash(
                'Mã độc giả hoặc email đã tồn tại.',
                'danger'
            )
        else:
            current_app.logger.exception(
                'Lỗi khi thêm độc giả'
            )
            flash('Không thể thêm độc giả.', 'danger')

    finally:
        cursor.close()
        conn.close()

    return render_template(
        'docgia/form.html',
        docgia=data,
        is_edit=False,
        today=date.today().isoformat()
    )


#Update độc giả
@docgia_bp.route('/edit/<string:ma_docgia>',
                 methods=['GET', 'POST'])
def edit(ma_docgia):

    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    try:
        # Hiển thị form chỉnh sửa
        if request.method == 'GET':

            cursor.execute("""
                SELECT *
                FROM DOCGIA
                WHERE MaDocGia = %s
            """, (ma_docgia,))

            docgia = cursor.fetchone()

            if not docgia:
                abort(404)

            return render_template(
                'docgia/form.html',
                docgia=docgia,
                is_edit=True,
                today=date.today().isoformat()
            )

        # Nhận dữ liệu chỉnh sửa
        data, errors = validate_docgia(
            request.form,
            is_edit=True
        )

        # Không cho thay đổi mã độc giả
        data['MaDocGia'] = ma_docgia

        if errors:
            for error in errors:
                flash(error, 'danger')

            return render_template(
                'docgia/form.html',
                docgia=data,
                is_edit=True,
                today=date.today().isoformat()
            )

        conn.start_transaction()

        # Kiểm tra và khóa bản ghi cần sửa
        cursor.execute("""
            SELECT MaDocGia
            FROM DOCGIA
            WHERE MaDocGia = %s
            FOR UPDATE
        """, (ma_docgia,))

        if not cursor.fetchone():
            conn.rollback()
            abort(404)

        # Kiểm tra email của độc giả khác
        if data['Email']:

            cursor.execute("""
                SELECT MaDocGia
                FROM DOCGIA
                WHERE Email = %s
                    AND MaDocGia <> %s
            """, (
                data['Email'],
                ma_docgia
            ))

            if cursor.fetchone():
                raise ValueError(
                    'Email đã được độc giả khác sử dụng.'
                )

        # Cập nhật dữ liệu
        sql = """
            UPDATE DOCGIA
            SET
                HoTen = %s,
                NgaySinh = %s,
                GioiTinh = %s,
                SoDienThoai = %s,
                Email = %s,
                DiaChi = %s
            WHERE MaDocGia = %s
        """

        cursor.execute(sql, (
            data['HoTen'],
            data['NgaySinh'],
            data['GioiTinh'],
            data['SoDienThoai'],
            data['Email'],
            data['DiaChi'],
            ma_docgia
        ))

        conn.commit()

        flash(
            'Cập nhật độc giả thành công!',
            'success'
        )

        return redirect(
            url_for('docgia.detail', ma_docgia=ma_docgia)
        )

    except ValueError as e:
        conn.rollback()
        flash(str(e), 'danger')

    except Error as e:
        conn.rollback()

        if e.errno == 1062:
            flash('Email đã được sử dụng.', 'danger')
        else:
            current_app.logger.exception(
                'Lỗi khi cập nhật độc giả'
            )
            flash('Không thể cập nhật độc giả.', 'danger')

        if request.method == 'GET':
            abort(500)

    finally:
        cursor.close()
        conn.close()

    return render_template(
        'docgia/form.html',
        docgia=data,
        is_edit=True,
        today=date.today().isoformat()
    )


# Xem chi tiết và lịch sử mượn trả
@docgia_bp.route('/detail/<string:ma_docgia>')
def detail(ma_docgia):

    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    try:
        # Lấy thông tin độc giả
        cursor.execute("""
            SELECT *
            FROM DOCGIA
            WHERE MaDocGia = %s
        """, (ma_docgia,))

        docgia = cursor.fetchone()

        if not docgia:
            abort(404)

        # Thống kê mượn trả
        cursor.execute("""
            SELECT
                COUNT(DISTINCT pm.MaPhieu)
                    AS TongPhieuMuon,

                COUNT(ct.MaChiTiet)
                    AS TongLuotMuon,

                COALESCE(SUM(
                    CASE
                        WHEN ct.MaChiTiet IS NOT NULL
                             AND ct.NgayTra IS NULL
                        THEN 1
                        ELSE 0
                    END
                ), 0) AS DangMuon,

                COALESCE(SUM(
                    CASE
                        WHEN ct.NgayTra IS NOT NULL
                        THEN 1
                        ELSE 0
                    END
                ), 0) AS DaTra,

                COALESCE(SUM(
                    CASE
                        WHEN ct.MaChiTiet IS NOT NULL
                             AND ct.NgayTra IS NULL
                             AND pm.HanTra < CURDATE()
                        THEN 1
                        ELSE 0
                    END
                ), 0) AS QuaHan

            FROM PHIEUMUON pm

            LEFT JOIN CHITIETMUON ct
                ON pm.MaPhieu = ct.MaPhieu

            WHERE pm.MaDocGia = %s
        """, (ma_docgia,))

        stats = cursor.fetchone()

        # Lấy lịch sử mượn trả
        cursor.execute("""
            SELECT
                pm.MaPhieu,
                ct.MaChiTiet,
                cs.MaCuonSach,
                s.MaSach,
                s.TenSach,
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
                END AS TrangThai,

                GREATEST(
                    DATEDIFF(
                        COALESCE(ct.NgayTra, CURDATE()),
                        pm.HanTra
                    ),
                    0
                ) AS SoNgayTre

            FROM PHIEUMUON pm

            JOIN CHITIETMUON ct
                ON pm.MaPhieu = ct.MaPhieu

            JOIN CUONSACH cs
                ON ct.MaCuonSach = cs.MaCuonSach

            JOIN SACH s
                ON cs.MaSach = s.MaSach

            WHERE pm.MaDocGia = %s

            ORDER BY
                pm.NgayMuon DESC,
                pm.MaPhieu DESC,
                ct.MaChiTiet ASC

        """, (ma_docgia,))

        lichsu = cursor.fetchall()

        return render_template(
            'docgia/detail.html',
            docgia=docgia,
            stats=stats,
            lichsu=lichsu
        )

    finally:
        cursor.close()
        conn.close()

# Xoá độc giả
@docgia_bp.route('/delete/<string:ma_docgia>',
                 methods=['POST'])
def delete(ma_docgia):

    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    try:
        conn.start_transaction()

        # Kiểm tra độc giả có tồn tại không
        cursor.execute("""
            SELECT MaDocGia, HoTen
            FROM DOCGIA
            WHERE MaDocGia = %s
            FOR UPDATE
        """, (ma_docgia,))

        docgia = cursor.fetchone()

        if not docgia:
            raise ValueError('Độc giả không tồn tại.')

        # Kiểm tra lịch sử mượn
        cursor.execute("""
            SELECT COUNT(*) AS SoPhieuMuon
            FROM PHIEUMUON
            WHERE MaDocGia = %s
        """, (ma_docgia,))

        so_phieu = cursor.fetchone()['SoPhieuMuon']

        if so_phieu > 0:
            raise ValueError(
                f'Không thể xóa độc giả vì đã có '
                f'{so_phieu} phiếu mượn.'
            )

        # Xóa độc giả
        cursor.execute("""
            DELETE FROM DOCGIA
            WHERE MaDocGia = %s
        """, (ma_docgia,))

        conn.commit()

        flash(
            'Xóa độc giả thành công!',
            'success'
        )

    except ValueError as e:
        conn.rollback()
        flash(str(e), 'warning')

    except Error as e:
        conn.rollback()

        if e.errno == 1451:
            flash(
                'Không thể xóa vì độc giả đang được '
                'tham chiếu bởi dữ liệu mượn trả.',
                'danger'
            )
        else:
            current_app.logger.exception(
                'Lỗi khi xóa độc giả'
            )
            flash('Không thể xóa độc giả.', 'danger')

    finally:
        cursor.close()
        conn.close()

    return redirect(url_for('docgia.index'))