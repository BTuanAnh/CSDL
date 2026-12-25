
import unittest

from unittest.mock import patch

import mysql.connector

from werkzeug.security import generate_password_hash

from app import app

from database import get_db_connection

from routes.nhanvien import (
    create_employee_with_account,
    insert_staff_account,
    close_db
)


class EmployeeTransactionTest(unittest.TestCase):

    TEST_EMPLOYEE_ID = "NV99990001"
    TEST_ACCOUNT_ID = "TK99990001"
    TEST_USERNAME = "rollback_test_99990001"

    def setUp(self):

        self.app_context = app.app_context()
        self.app_context.push()

        self.addCleanup(
            self.app_context.pop
        )

        self.data = {
            "MaNhanVien": self.TEST_EMPLOYEE_ID,
            "HoTen": "Nhan vien kiem thu rollback",
            "NgaySinh": "",
            "GioiTinh": "",
            "SoDienThoai": "",
            "Email": "",
            "DiaChi": "",

            "MaTaiKhoan": self.TEST_ACCOUNT_ID,
            "TenDangNhap": self.TEST_USERNAME
        }

        self.password_hash = generate_password_hash(
            "Test-Only-Rollback-12345",
            method="scrypt"
        )

        connection = None
        cursor = None

        try:

            connection = get_db_connection()

            cursor = connection.cursor(
                dictionary=True
            )

            # Bao dam dang dung database kiem thu
            cursor.execute("""
                SELECT DATABASE() AS DatabaseName
            """)

            database_name = cursor.fetchone()[
                "DatabaseName"
            ]

            self.assertEqual(
                database_name,
                "QuanLyThuVienMini_Test",
                "Chi duoc chay tren database kiem thu."
            )

            # Kiem tra ma nhan vien thu nghiem
            cursor.execute("""
                SELECT COUNT(*) AS Total
                FROM NHANVIEN
                WHERE MaNhanVien = %s
            """, (self.TEST_EMPLOYEE_ID,))

            self.assertEqual(
                cursor.fetchone()["Total"],
                0,
                "Ma nhan vien test da ton tai."
            )

            # Kiem tra ma tai khoan va username
            cursor.execute("""
                SELECT COUNT(*) AS Total
                FROM TAIKHOAN
                WHERE MaTaiKhoan = %s
                   OR TenDangNhap = %s
            """, (
                self.TEST_ACCOUNT_ID,
                self.TEST_USERNAME
            ))

            self.assertEqual(
                cursor.fetchone()["Total"],
                0,
                "Tai khoan test da ton tai."
            )

            # Lay ma tai khoan ADMIN dang ton tai
            cursor.execute("""
                SELECT MaTaiKhoan
                FROM TAIKHOAN
                WHERE VaiTro = 'ADMIN'
            """)

            admins = cursor.fetchall()

            self.assertEqual(
                len(admins),
                1,
                "Database test phai co dung mot ADMIN."
            )

            self.existing_account_id = admins[0][
                "MaTaiKhoan"
            ]

        finally:

            close_db(cursor, connection)


    def test_rollback_when_second_insert_fails(self):

        second_insert_reached = False

        def force_duplicate_account(
            cursor,
            data,
            password_hash
        ):

            nonlocal second_insert_reached

            second_insert_reached = True

            # Xac nhan INSERT NHANVIEN da thanh cong
            # trong Transaction hien tai.
            cursor.execute("""
                SELECT COUNT(*) AS Total
                FROM NHANVIEN
                WHERE MaNhanVien = %s
            """, (self.TEST_EMPLOYEE_ID,))

            self.assertEqual(
                cursor.fetchone()["Total"],
                1,
                "INSERT NHANVIEN chua thanh cong."
            )

            # Tao ban sao du lieu va thay ma tai khoan
            # bang ma ADMIN dang ton tai.
            invalid_data = data.copy()

            invalid_data["MaTaiKhoan"] = (
                self.existing_account_id
            )

            # Goi INSERT that de MySQL phat sinh
            # loi PRIMARY KEY 1062.
            insert_staff_account(
                cursor,
                invalid_data,
                password_hash
            )

        # Chi thay the ham trong tien trinh test.
        with patch(
            "routes.nhanvien.insert_staff_account",
            side_effect=force_duplicate_account
        ):

            with self.assertRaises(
                mysql.connector.Error
            ) as context:

                create_employee_with_account(
                    self.data,
                    self.password_hash
                )

        self.assertTrue(
            second_insert_reached,
            "Chua thuc hien INSERT thu hai."
        )

        self.assertEqual(
            context.exception.errno,
            1062,
            "Loi mong doi la trung PRIMARY KEY."
        )

        # Mo connection moi de kiem tra du lieu
        # sau khi Transaction da ket thuc.
        connection = None
        cursor = None

        try:

            connection = get_db_connection()

            cursor = connection.cursor(
                dictionary=True
            )

            cursor.execute("""
                SELECT COUNT(*) AS Total
                FROM NHANVIEN
                WHERE MaNhanVien = %s
            """, (self.TEST_EMPLOYEE_ID,))

            employee_count = cursor.fetchone()[
                "Total"
            ]

            cursor.execute("""
                SELECT COUNT(*) AS Total
                FROM TAIKHOAN
                WHERE MaNhanVien = %s
                   OR MaTaiKhoan = %s
                   OR TenDangNhap = %s
            """, (
                self.TEST_EMPLOYEE_ID,
                self.TEST_ACCOUNT_ID,
                self.TEST_USERNAME
            ))

            account_count = cursor.fetchone()[
                "Total"
            ]

            self.assertEqual(
                employee_count,
                0,
                "ROLLBACK NHANVIEN that bai."
            )

            self.assertEqual(
                account_count,
                0,
                "Con ton tai tai khoan thu nghiem."
            )

            print(
                "\nPASS: INSERT NHANVIEN da thanh cong "
                "truoc khi INSERT TAIKHOAN that bai."
            )

            print(
                "PASS: MySQL phat sinh loi 1062."
            )

            print(
                "PASS: ROLLBACK khong de lai "
                "ban ghi thu nghiem."
            )

        finally:

            close_db(cursor, connection)


if __name__ == "__main__":

    unittest.main(verbosity=2)
