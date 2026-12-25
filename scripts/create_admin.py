
import re
import sys
import getpass
import warnings

import mysql.connector

from werkzeug.security import (
    generate_password_hash,
    check_password_hash
)

from database import get_db_connection


# =====================================================
# 1. CAU HINH MAC DINH
# =====================================================

DEFAULT_ACCOUNT_ID = "TK001"
DEFAULT_EMPLOYEE_ID = "NV001"
DEFAULT_USERNAME = "admin"

MIN_PASSWORD_LENGTH = 12
MAX_PASSWORD_LENGTH = 128


# =====================================================
# 2. KIEM TRA DU LIEU
# =====================================================

def validate_account_id(account_id):
    return bool(
        re.fullmatch(r"TK[0-9]{3,8}", account_id)
    )


def validate_employee_id(employee_id):
    return bool(
        re.fullmatch(r"NV[0-9]{3,8}", employee_id)
    )


def validate_username(username):
    return bool(
        re.fullmatch(
            r"[a-z0-9_.-]{3,50}",
            username
        )
    )


def validate_password(password, username):
    errors = []

    if len(password) < MIN_PASSWORD_LENGTH:
        errors.append(
            "Mật khẩu phải có ít nhất 12 ký tự."
        )

    if len(password) > MAX_PASSWORD_LENGTH:
        errors.append(
            "Mật khẩu không được vượt quá 128 ký tự."
        )

    if password != password.strip():
        errors.append(
            "Mật khẩu không được có khoảng trắng "
            "ở đầu hoặc cuối."
        )

    if password.casefold() == username.casefold():
        errors.append(
            "Mật khẩu không được trùng tên đăng nhập."
        )

    return errors


# =====================================================
# 3. NHAP MAT KHAU AN TOAN
# =====================================================

def input_password(username):
    while True:

        # Dung lai neu terminal khong the an mat khau
        with warnings.catch_warnings():
            warnings.simplefilter(
                "error",
                getpass.GetPassWarning
            )

            password = getpass.getpass(
                "Nhập mật khẩu ADMIN: "
            )

            confirm_password = getpass.getpass(
                "Nhập lại mật khẩu ADMIN: "
            )

        errors = validate_password(
            password,
            username
        )

        if errors:
            for error in errors:
                print(f"[LỖI] {error}")

            continue

        if password != confirm_password:
            print(
                "[LỖI] Hai mật khẩu không khớp."
            )
            continue

        return password


# =====================================================
# 4. KIEM TRA ADMIN DA TON TAI
# =====================================================

def get_existing_admin(cursor):
    cursor.execute(
        """
        SELECT
            MaTaiKhoan,
            MaNhanVien,
            TenDangNhap,
            TrangThai
        FROM TAIKHOAN
        WHERE VaiTro = %s
        LIMIT 1
        """,
        ("ADMIN",)
    )

    return cursor.fetchone()


# =====================================================
# 5. HIEN THI DANH SACH NHAN VIEN
# =====================================================

def show_employees(cursor):
    cursor.execute(
        """
        SELECT
            nv.MaNhanVien,
            nv.HoTen,
            tk.MaTaiKhoan
        FROM NHANVIEN AS nv
        LEFT JOIN TAIKHOAN AS tk
            ON nv.MaNhanVien = tk.MaNhanVien
        ORDER BY nv.MaNhanVien
        """
    )

    employees = cursor.fetchall()

    print("\nDANH SÁCH NHÂN VIÊN")
    print("-" * 55)

    for employee in employees:
        status = (
            "Đã có tài khoản"
            if employee["MaTaiKhoan"]
            else "Chưa có tài khoản"
        )

        print(
            f'{employee["MaNhanVien"]} | '
            f'{employee["HoTen"]} | '
            f'{status}'
        )

    print("-" * 55)

    return employees


# =====================================================
# 6. KHOI TAO TAI KHOAN ADMIN
# =====================================================

def create_admin():

    connection = None
    cursor = None

    try:
        print("=" * 55)
        print("KHỞI TẠO TÀI KHOẢN ADMIN")
        print("HỆ THỐNG QUẢN LÝ THƯ VIỆN MINI")
        print("=" * 55)

        # ---------------------------------------------
        # Kiem tra database truoc khi nhap du lieu
        # ---------------------------------------------

        connection = get_db_connection()
        connection.autocommit = True

        cursor = connection.cursor(dictionary=True)

        cursor.execute("SELECT DATABASE() AS DbName")
        database_name = cursor.fetchone()["DbName"]

        if database_name.lower() != "quanlythuvienmini":
            print("[LỖI] Kết nối sai cơ sở dữ liệu.")
            return False

        print(
            f"[OK] Đã kết nối database: "
            f"{database_name}"
        )

        # Kiem tra ADMIN da ton tai hay chua
        existing_admin = get_existing_admin(cursor)

        if existing_admin:
            print(
                "\n[THÔNG BÁO] ADMIN đã tồn tại."
            )

            print(
                "Mã tài khoản:",
                existing_admin["MaTaiKhoan"]
            )

            print(
                "Tên đăng nhập:",
                existing_admin["TenDangNhap"]
            )

            print(
                "Trạng thái:",
                existing_admin["TrangThai"]
            )

            print("Không thực hiện thay đổi dữ liệu.")
            return False

        employees = show_employees(cursor)

        available_employees = {
            employee["MaNhanVien"].upper(): employee
            for employee in employees
            if employee["MaTaiKhoan"] is None
        }

        if not available_employees:
            print(
                "[LỖI] Không có nhân viên nào "
                "đủ điều kiện cấp tài khoản."
            )
            return False

        # Dong ket noi trong luc cho nguoi dung nhap
        cursor.close()
        cursor = None

        connection.close()
        connection = None

        # ---------------------------------------------
        # Nhap thong tin tai khoan
        # ---------------------------------------------

        account_id = (
            input(
                f"Mã tài khoản "
                f"[{DEFAULT_ACCOUNT_ID}]: "
            ).strip().upper()
            or DEFAULT_ACCOUNT_ID
        )

        if not validate_account_id(account_id):
            print(
                "[LỖI] Mã tài khoản không hợp lệ."
            )
            return False

        employee_id = (
            input(
                f"Mã nhân viên "
                f"[{DEFAULT_EMPLOYEE_ID}]: "
            ).strip().upper()
            or DEFAULT_EMPLOYEE_ID
        )

        if not validate_employee_id(employee_id):
            print(
                "[LỖI] Mã nhân viên không hợp lệ."
            )
            return False

        if employee_id not in available_employees:
            print(
                "[LỖI] Nhân viên không tồn tại "
                "hoặc đã có tài khoản."
            )
            return False

        username = (
            input(
                f"Tên đăng nhập "
                f"[{DEFAULT_USERNAME}]: "
            ).strip().lower()
            or DEFAULT_USERNAME
        )

        if not validate_username(username):
            print(
                "[LỖI] Tên đăng nhập phải có "
                "từ 3 đến 50 ký tự hợp lệ."
            )
            return False

        # Nhap mat khau khong hien thi tren terminal
        password = input_password(username)

        # ---------------------------------------------
        # Bam va kiem tra mat khau
        # ---------------------------------------------

        password_hash = generate_password_hash(
            password,
            method="scrypt"
        )

        if len(password_hash) > 255:
            print(
                "[LỖI] Giá trị băm vượt quá "
                "kích thước cột MatKhauHash."
            )
            return False

        if not check_password_hash(
            password_hash,
            password
        ):
            print(
                "[LỖI] Không thể xác minh mật khẩu."
            )
            return False

        del password

        # ---------------------------------------------
        # Xac nhan truoc khi ghi database
        # ---------------------------------------------

        employee = available_employees[employee_id]

        print("\nTHÔNG TIN TÀI KHOẢN DỰ KIẾN")
        print("-" * 55)

        print("Mã tài khoản:", account_id)
        print("Mã nhân viên:", employee_id)
        print("Họ tên:", employee["HoTen"])
        print("Tên đăng nhập:", username)
        print("Vai trò: ADMIN")
        print("Trạng thái: HoatDong")
        print("Mật khẩu: Đã băm an toàn")

        print("-" * 55)

        confirmation = input(
            "Nhập YES để xác nhận khởi tạo: "
        ).strip()

        if confirmation != "YES":
            print("Đã hủy thao tác khởi tạo.")
            return False

        # ---------------------------------------------
        # Mo ket noi moi va bat dau Transaction
        # ---------------------------------------------

        connection = get_db_connection()
        connection.autocommit = False

        cursor = connection.cursor(dictionary=True)

        connection.start_transaction()

        # Kiem tra lai ADMIN trong Transaction
        if get_existing_admin(cursor):
            connection.rollback()

            print(
                "[LỖI] ADMIN đã được khởi tạo "
                "bởi một tiến trình khác."
            )
            return False

        # Khoa ho so nhan vien trong Transaction
        cursor.execute(
            """
            SELECT MaNhanVien, HoTen
            FROM NHANVIEN
            WHERE MaNhanVien = %s
            FOR UPDATE
            """,
            (employee_id,)
        )

        current_employee = cursor.fetchone()

        if not current_employee:
            connection.rollback()

            print(
                "[LỖI] Nhân viên không còn tồn tại."
            )
            return False

        # Kiem tra nhan vien da co tai khoan
        cursor.execute(
            """
            SELECT MaTaiKhoan
            FROM TAIKHOAN
            WHERE MaNhanVien = %s
            """,
            (employee_id,)
        )

        if cursor.fetchone():
            connection.rollback()

            print(
                "[LỖI] Nhân viên đã có tài khoản."
            )
            return False

        # Kiem tra trung ma tai khoan
        cursor.execute(
            """
            SELECT MaTaiKhoan
            FROM TAIKHOAN
            WHERE MaTaiKhoan = %s
            """,
            (account_id,)
        )

        if cursor.fetchone():
            connection.rollback()

            print(
                "[LỖI] Mã tài khoản đã tồn tại."
            )
            return False

        # Kiem tra trung ten dang nhap
        cursor.execute(
            """
            SELECT MaTaiKhoan
            FROM TAIKHOAN
            WHERE TenDangNhap = %s
            """,
            (username,)
        )

        if cursor.fetchone():
            connection.rollback()

            print(
                "[LỖI] Tên đăng nhập đã tồn tại."
            )
            return False

        # ---------------------------------------------
        # INSERT tai khoan ADMIN
        # ---------------------------------------------

        cursor.execute(
            """
            INSERT INTO TAIKHOAN (
                MaTaiKhoan,
                MaNhanVien,
                TenDangNhap,
                MatKhauHash,
                VaiTro,
                TrangThai
            )
            VALUES (%s, %s, %s, %s, %s, %s)
            """,
            (
                account_id,
                employee_id,
                username,
                password_hash,
                "ADMIN",
                "HoatDong"
            )
        )

        if cursor.rowcount != 1:
            connection.rollback()

            print(
                "[LỖI] Không thể tạo tài khoản ADMIN."
            )
            return False

        # ---------------------------------------------
        # COMMIT Transaction
        # ---------------------------------------------

        connection.commit()

        print("\n" + "=" * 55)
        print("[THÀNH CÔNG] Đã khởi tạo ADMIN!")
        print("Mã tài khoản:", account_id)
        print("Tên đăng nhập:", username)
        print("Nhân viên:", current_employee["HoTen"])
        print("Vai trò: ADMIN")
        print("=" * 55)

        return True

    except mysql.connector.Error as error:

        if connection is not None:
            try:
                connection.rollback()
            except mysql.connector.Error:
                pass

        if error.errno == 1062:
            print(
                "[LỖI] Vi phạm ràng buộc UNIQUE. "
                "ADMIN, mã tài khoản, tên đăng nhập "
                "hoặc liên kết nhân viên đã tồn tại."
            )

        elif error.errno == 1452:
            print(
                "[LỖI] Nhân viên không tồn tại "
                "hoặc vi phạm khóa ngoại."
            )

        elif error.errno in (1205, 1213):
            print(
                "[LỖI] Xung đột Transaction. "
                "Hãy kiểm tra dữ liệu trước khi thử lại."
            )

        else:
            print(
                f"[LỖI MYSQL] Mã lỗi: {error.errno}"
            )

        print(
            "Hãy kiểm tra trạng thái database "
            "trước khi chạy lại."
        )

        return False

    except (KeyboardInterrupt, EOFError):

        if connection is not None:
            try:
                connection.rollback()
            except mysql.connector.Error:
                pass

        print("\nĐã dừng thao tác khởi tạo.")
        return False

    except getpass.GetPassWarning:
        print(
            "[LỖI] Terminal không hỗ trợ ẩn mật khẩu. "
            "Hãy sử dụng CMD hoặc PowerShell."
        )
        return False

    except Exception as error:

        if connection is not None:
            try:
                connection.rollback()
            except mysql.connector.Error:
                pass

        print(
            "[LỖI HỆ THỐNG]",
            type(error).__name__
        )

        return False

    finally:

        if cursor is not None:
            try:
                cursor.close()
            except mysql.connector.Error:
                pass

        if connection is not None:
            try:
                connection.close()
            except mysql.connector.Error:
                pass


# =====================================================
# 7. DIEM BAT DAU CHUONG TRINH
# =====================================================

if __name__ == "__main__":
    success = create_admin()
    sys.exit(0 if success else 1)
