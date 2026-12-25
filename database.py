
import mysql.connector
from config import Config


def get_db_connection():
    """
    Tạo và trả về kết nối đến MySQL.
    """

    connection = mysql.connector.connect(
        host=Config.DB_HOST,
        port=Config.DB_PORT,
        user=Config.DB_USER,
        password=Config.DB_PASSWORD,
        database=Config.DB_NAME,
        charset="utf8mb4",
        connection_timeout=5
    )

    return connection


def test_connection():
    """
    Kiểm tra kết nối cơ sở dữ liệu.
    """

    connection = None
    cursor = None

    try:
        connection = get_db_connection()
        cursor = connection.cursor()

        cursor.execute("SELECT DATABASE(), VERSION()")
        result = cursor.fetchone()

        print("Ket noi MySQL thanh cong!")
        print("Database:", result[0])
        print("MySQL Version:", result[1])

    except mysql.connector.Error as error:
        print("Loi ket noi MySQL:", error)

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


if __name__ == "__main__":
    test_connection()
