
# ==================================================
# KHOI TAO TAI KHOAN STAFF
# MINI LIBRARY MANAGEMENT SYSTEM
# ==================================================

import re
import warnings

from getpass import getpass, GetPassWarning

import mysql.connector

from werkzeug.security import (
    generate_password_hash,
    check_password_hash
)

from database import get_db_connection


# ==================================================
# 1. CAU HINH MAC DINH
# ==================================================

EXPECTED_DATABASE = "QuanLyThuVienMini"

DEFAULT_EMPLOYEE_ID = "NV002"

DEFAULT_ACCOUNT_ID = "TK002"

DEFAULT_USERNAME = "nam02"

MIN_USERNAME_LENGTH = 4
MAX_USERNAME_LENGTH = 50

MIN_PASSWORD_LENGTH = 12
MAX_PASSWORD_LENGTH = 128

EMPLOYEE_CODE_PATTERN = r"NV[0-9]{3,8}"

ACCOUNT_CODE_PATTERN = r"TK[0-9]{3,8}"

USERNAME_PATTERN = r"[a-z0-9._-]+"


# ==================================================
# 2. NGOAI LE NGHIEP VU
# ==================================================

class StaffCreationError(Exception):

    pass


# ==================================================
# 3. DONG KET NOI DATABASE
# ==================================================

def close_db(cursor, connection):

    try:

        if cursor is not None:

            cursor.close()

    finally:

        if connection is not None:

            connection.close()


# ==================================================
# 4. KIEM TRA DATABASE DANG SU DUNG
# ==================================================

def verify_database(cursor):

    cursor.execute("""
        SELECT DATABASE() AS DatabaseName
    """)

    result = cursor.fetchone()

    database_name = result["DatabaseName"]

    if (
        not database_name
        or database_name.lower()
        != EXPECTED_DATABASE.lower()
    ):

        raise StaffCreationError(
            f"Database khong hop le: {database_name}. "
            f"Yeu cau: {EXPECTED_DATABASE}."
        )

    return database_name


# ==================================================
# 5. HIEN THI NHAN VIEN CHUA CO TAI KHOAN
# ==================================================

def show_available_employees():

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        database_name = verify_database(cursor)

        print(f"\nDatabase: {database_name}")

        cursor.execute("""
            SELECT
                nv.MaNhanVien,
                nv.HoTen

            FROM NHANVIEN nv

            LEFT JOIN TAIKHOAN tk
                ON nv.MaNhanVien = tk.MaNhanVien

            WHERE tk.MaTaiKhoan IS NULL

            ORDER BY nv.MaNhanVien
        """)

        employees = cursor.fetchall()

        print("\nNHAN VIEN CHUA CO TAI KHOAN")
        print("-" * 50)

        if not employees:

            print(
                "Tat ca nhan vien da co tai khoan."
            )

            return False

        for employee in employees:

            print(
                f"{employee['MaNhanVien']} - "
                f"{employee['HoTen']}"
            )

        print("-" * 50)

        return True

    finally:

        close_db(cursor, connection)


# ==================================================
# 6. NHAP DU LIEU CO GIA TRI MAC DINH
# ==================================================

def input_with_default(label, default_value):

    value = input(
        f"{label} [{default_value}]: "
    ).strip()

    return value or default_value


# ==================================================
# 7. NHAP THONG TIN TAI KHOAN
# ==================================================

def read_account_data():

    print("\nNHAP THONG TIN TAI KHOAN STAFF")
    print("-" * 50)

    employee_id = input_with_default(
        "Ma nhan vien",
        DEFAULT_EMPLOYEE_ID
    ).upper()

    account_id = input_with_default(
        "Ma tai khoan",
        DEFAULT_ACCOUNT_ID
    ).upper()

    username = input_with_default(
        "Ten dang nhap",
        DEFAULT_USERNAME
    ).lower()

    return {
        "MaNhanVien": employee_id,
        "MaTaiKhoan": account_id,
        "TenDangNhap": username
    }


# ==================================================
# 8. VALIDATION THONG TIN TAI KHOAN
# ==================================================

def validate_account_data(data):

    errors = []

    employee_id = data["MaNhanVien"]

    account_id = data["MaTaiKhoan"]

    username = data["TenDangNhap"]

    # Kiem tra ma nhan vien.

    if not re.fullmatch(
        EMPLOYEE_CODE_PATTERN,
        employee_id
    ):

        errors.append(
            "Ma nhan vien phai bat dau bang NV "
            "va theo sau boi 3 den 8 chu so."
        )

    # Kiem tra ma tai khoan.

    if not re.fullmatch(
        ACCOUNT_CODE_PATTERN,
        account_id
    ):

        errors.append(
            "Ma tai khoan phai bat dau bang TK "
            "va theo sau boi 3 den 8 chu so."
        )

    # Kiem tra do dai ten dang nhap.

    if not (
        MIN_USERNAME_LENGTH
        <= len(username)
        <= MAX_USERNAME_LENGTH
    ):

        errors.append(
            f"Ten dang nhap phai co tu "
            f"{MIN_USERNAME_LENGTH} den "
            f"{MAX_USERNAME_LENGTH} ky tu."
        )

    # Kiem tra ky tu ten dang nhap.

    elif not re.fullmatch(
        USERNAME_PATTERN,
        username
    ):

        errors.append(
            "Ten dang nhap chi duoc chua "
            "a-z, 0-9, dau cham, "
            "gach duoi va gach ngang."
        )

    return errors


# ==================================================
# 9. TRUY VAN NHAN VIEN
# ==================================================

def get_employee(
    cursor,
    employee_id,
    for_update=False
):

    query = """
        SELECT
            MaNhanVien,
            HoTen

        FROM NHANVIEN

        WHERE MaNhanVien = %s
    """

    if for_update:

        query += " FOR UPDATE"

    cursor.execute(
        query,
        (employee_id,)
    )

    return cursor.fetchone()


# ==================================================
# 10. KIEM TRA RANG BUOC TAI KHOAN
# ==================================================

def check_account_constraints(
    cursor,
    data,
    for_update=False
):

    # Kiem tra nhan vien ton tai.

    employee = get_employee(
        cursor,
        data["MaNhanVien"],
        for_update=for_update
    )

    if employee is None:

        raise StaffCreationError(
            "Nhan vien khong ton tai."
        )

    # Kiem tra nhan vien da co tai khoan.

    cursor.execute("""
        SELECT
            MaTaiKhoan,
            TenDangNhap,
            VaiTro,
            TrangThai

        FROM TAIKHOAN

        WHERE MaNhanVien = %s
    """, (employee["MaNhanVien"],))

    existing_account = cursor.fetchone()

    if existing_account is not None:

        raise StaffCreationError(
            f"Nhan vien {employee['MaNhanVien']} "
            f"da co tai khoan "
            f"{existing_account['MaTaiKhoan']} "
            f"({existing_account['VaiTro']}, "
            f"{existing_account['TrangThai']})."
        )

    # Kiem tra trung ma tai khoan.

    cursor.execute("""
        SELECT EXISTS (
            SELECT 1
            FROM TAIKHOAN
            WHERE MaTaiKhoan = %s
        ) AS IsExists
    """, (data["MaTaiKhoan"],))

    if cursor.fetchone()["IsExists"]:

        raise StaffCreationError(
            "Ma tai khoan da ton tai."
        )

    # Kiem tra trung ten dang nhap.

    cursor.execute("""
        SELECT EXISTS (
            SELECT 1
            FROM TAIKHOAN
            WHERE TenDangNhap = %s
        ) AS IsExists
    """, (data["TenDangNhap"],))

    if cursor.fetchone()["IsExists"]:

        raise StaffCreationError(
            "Ten dang nhap da duoc su dung."
        )

    return employee


# ==================================================
# 11. KIEM TRA DU LIEU TRUOC KHI NHAP MAT KHAU
# ==================================================

def precheck_account(data):

    connection = None
    cursor = None

    try:

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        verify_database(cursor)

        return check_account_constraints(
            cursor,
            data,
            for_update=False
        )

    finally:

        close_db(cursor, connection)


# ==================================================
# 12. NHAP MAT KHAU AN TOAN
# ==================================================

def read_password():

    print(
        f"\nMat khau phai co tu "
        f"{MIN_PASSWORD_LENGTH} den "
        f"{MAX_PASSWORD_LENGTH} ky tu."
    )

    print(
        "Ky tu mat khau se khong hien thi "
        "khi ban nhap."
    )

    # Khong cho phep getpass chuyen sang
    # che do nhap mat khau hien thi.

    with warnings.catch_warnings():

        warnings.simplefilter(
            "error",
            GetPassWarning
        )

        password = getpass(
            "Nhap mat khau: "
        )

        confirm_password = getpass(
            "Xac nhan mat khau: "
        )

    return password, confirm_password


# ==================================================
# 13. VALIDATION MAT KHAU
# ==================================================

def validate_password(
    password,
    confirm_password,
    username
):

    errors = []

    if not password:

        errors.append(
            "Mat khau khong duoc de trong."
        )

    elif not (
        MIN_PASSWORD_LENGTH
        <= len(password)
        <= MAX_PASSWORD_LENGTH
    ):

        errors.append(
            f"Mat khau phai co tu "
            f"{MIN_PASSWORD_LENGTH} den "
            f"{MAX_PASSWORD_LENGTH} ky tu."
        )

    elif password != password.strip():

        errors.append(
            "Mat khau khong duoc co khoang trang "
            "o dau hoac cuoi."
        )

    elif password.casefold() == username.casefold():

        errors.append(
            "Mat khau khong duoc giong "
            "ten dang nhap."
        )

    if password != confirm_password:

        errors.append(
            "Mat khau xac nhan khong khop."
        )

    return errors


# ==================================================
# 14. BAM MAT KHAU BANG WERKZEUG
# ==================================================

def hash_password(password):

    password_hash = generate_password_hash(
        password,
        method="scrypt"
    )

    # Kiem tra gioi han VARCHAR(255).

    if len(password_hash) > 255:

        raise StaffCreationError(
            "Password hash vuot qua "
            "gioi han database."
        )

    # Kiem tra hash vua tao.

    if not check_password_hash(
        password_hash,
        password
    ):

        raise StaffCreationError(
            "Khong the xac minh password hash."
        )

    return password_hash


# ==================================================
# 15. INSERT TAI KHOAN STAFF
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
            %s,
            %s,
            %s,
            %s,
            'STAFF',
            'HoatDong'
        )
    """, (
        data["MaTaiKhoan"],
        data["MaNhanVien"],
        data["TenDangNhap"],
        password_hash
    ))

    if cursor.rowcount != 1:

        raise StaffCreationError(
            "So ban ghi INSERT khong hop le."
        )


# ==================================================
# 16. TRANSACTION TAO TAI KHOAN STAFF
# ==================================================

def create_staff_transaction(
    data,
    password_hash
):

    connection = None
    cursor = None

    try:

        # Mo ket noi moi.

        connection = get_db_connection()

        # Bat dau Transaction.

        connection.start_transaction()

        cursor = connection.cursor(
            dictionary=True
        )

        verify_database(cursor)

        # Kiem tra lai va khoa nhan vien.

        employee = check_account_constraints(
            cursor,
            data,
            for_update=True
        )

        # Su dung ma nhan vien tu database.

        account_data = {
            "MaTaiKhoan": data["MaTaiKhoan"],

            "MaNhanVien": employee["MaNhanVien"],

            "TenDangNhap": data["TenDangNhap"]
        }

        # INSERT tai khoan.

        insert_staff_account(
            cursor,
            account_data,
            password_hash
        )

        # Luu thay doi.

        connection.commit()

        return employee

    except BaseException:

        # Rollback ca khi nguoi dung nhan Ctrl+C.

        if connection is not None:

            try:

                if connection.in_transaction:

                    connection.rollback()

                    print(
                        "\nDa thuc hien ROLLBACK."
                    )

            except mysql.connector.Error:

                print(
                    "\nKhong the xac nhan ROLLBACK. "
                    "Can kiem tra lai database."
                )

        raise

    finally:

        close_db(cursor, connection)


# ==================================================
# 17. HIEN THI THONG TIN XAC NHAN
# ==================================================

def show_confirmation(employee, data):

    print("\nXAC NHAN KHOI TAO TAI KHOAN")
    print("=" * 50)

    print(
        f"Ma nhan vien : "
        f"{employee['MaNhanVien']}"
    )

    print(
        f"Ho ten       : "
        f"{employee['HoTen']}"
    )

    print(
        f"Ma tai khoan : "
        f"{data['MaTaiKhoan']}"
    )

    print(
        f"Ten dang nhap: "
        f"{data['TenDangNhap']}"
    )

    print("Vai tro      : STAFF")

    print("Trang thai   : HoatDong")

    print("Mat khau     : Da duoc bam")

    print("=" * 50)

    confirmation = input(
        "Nhap YES de xac nhan: "
    ).strip().upper()

    return confirmation == "YES"


# ==================================================
# 18. HIEN THI LOI VALIDATION
# ==================================================

def show_validation_errors(errors):

    print("\nDU LIEU KHONG HOP LE:")

    for error in errors:

        print(f"- {error}")


# ==================================================
# 19. XU LY LOI MYSQL
# ==================================================

def handle_mysql_error(error):

    print(f"\nMySQL Error Code: {error.errno}")

    if error.errno == 1062:

        print(
            "Ma tai khoan, ten dang nhap "
            "hoac tai khoan cua nhan vien "
            "da ton tai."
        )

    elif error.errno == 1452:

        print(
            "Vi pham khoa ngoai. "
            "Nhan vien khong con ton tai."
        )

    elif error.errno in (1205, 1213):

        print(
            "Xung dot Transaction. "
            "Vui long thu lai."
        )

    elif error.errno in (
        2002, 2003, 2006, 2013, 2055
    ):

        print(
            "Loi ket noi MySQL. "
            "Hay kiem tra TAIKHOAN "
            "truoc khi chay lai script."
        )

    elif error.errno == 1045:

        print(
            "MySQL tu choi ket noi. "
            "Kiem tra DB_USER va DB_PASSWORD."
        )

    elif error.errno == 1049:

        print(
            "Database khong ton tai. "
            "Kiem tra DB_NAME."
        )

    else:

        print(
            "Khong the hoan tat "
            "qua trinh tao tai khoan."
        )


# ==================================================
# 20. HAM MAIN
# ==================================================

def main():

    print("=" * 50)
    print("MINI LIBRARY MANAGEMENT SYSTEM")
    print("KHOI TAO TAI KHOAN STAFF")
    print("=" * 50)

    try:

        # Buoc 1: Hien thi nhan vien
        # chua co tai khoan.

        if not show_available_employees():

            return 0

        # Buoc 2: Nhap thong tin tai khoan.

        data = read_account_data()

        # Buoc 3: Validation.

        errors = validate_account_data(data)

        if errors:

            show_validation_errors(errors)

            return 1

        # Buoc 4: Kiem tra database.

        employee = precheck_account(data)

        print(
            f"\nNhan vien hop le: "
            f"{employee['HoTen']}"
        )

        # Buoc 5: Nhap mat khau.

        password, confirm_password = (
            read_password()
        )

        try:

            # Buoc 6: Validation mat khau.

            errors = validate_password(
                password,
                confirm_password,
                data["TenDangNhap"]
            )

            if errors:

                show_validation_errors(errors)

                return 1

            # Buoc 7: Bam mat khau.

            password_hash = hash_password(
                password
            )

        finally:

            del password
            del confirm_password

        try:

            # Buoc 8: Xac nhan.

            if not show_confirmation(
                employee,
                data
            ):

                print(
                    "\nDa huy khoi tao tai khoan. "
                    "Database khong thay doi."
                )

                return 0

            # Buoc 9: Thuc hien Transaction.

            employee = create_staff_transaction(
                data,
                password_hash
            )

        finally:

            del password_hash

        # Buoc 10: Thong bao thanh cong.

        print("\n" + "=" * 50)

        print(
            "TAO TAI KHOAN STAFF THANH CONG!"
        )

        print(
            f"Nhan vien   : "
            f"{employee['HoTen']}"
        )

        print(
            f"Ma nhan vien: "
            f"{employee['MaNhanVien']}"
        )

        print(
            f"Ma tai khoan: "
            f"{data['MaTaiKhoan']}"
        )

        print(
            f"Ten dang nhap: "
            f"{data['TenDangNhap']}"
        )

        print("Vai tro     : STAFF")

        print("Trang thai  : HoatDong")

        print("Transaction : COMMIT")

        print("=" * 50)

        return 0

    except StaffCreationError as error:

        print(f"\nLOI NGHIEP VU: {error}")

        return 1

    except mysql.connector.Error as error:

        handle_mysql_error(error)

        return 1

    except GetPassWarning:

        print(
            "\nTerminal khong ho tro "
            "nhap mat khau an toan. "
            "Hay su dung CMD trong VS Code."
        )

        return 1

    except (KeyboardInterrupt, EOFError):

        print(
            "\nDa dung script. Neu dung trong "
            "luc ghi du lieu, hay kiem tra "
            "lai TAIKHOAN."
        )

        return 130

    except Exception:

        print(
            "\nLoi xu ly noi bo. "
            "Hay kiem tra lai database "
            "va source code."
        )

        return 1


# ==================================================
# 21. ENTRY POINT
# ==================================================

if __name__ == "__main__":

    raise SystemExit(main())
