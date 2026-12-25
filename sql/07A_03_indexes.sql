-- ==================================================
-- DU AN: QUAN LY THU VIEN MINI
-- BUOC 7A.3: XAY DUNG INDEX
-- DBMS: MySQL 8.0.43
-- ==================================================

USE QuanLyThuVienMini;


#Triển khai Index thứ nhất – IDX_SACH_TenSach
7A.3.7. Xây dựng Index hỗ trợ tìm kiếm đầu sách
Bước 1: Phân tích truy vấn trước khi tạo Index
Chạy lần lượt ba câu lệnh:

-- Tim kiem chinh xac
EXPLAIN
SELECT *
FROM SACH
WHERE TenSach = 'Đắc Nhân Tâm';

-- Tim kiem theo tien to
EXPLAIN
SELECT *
FROM SACH
WHERE TenSach LIKE 'Đắc%';

-- Tim kiem tu khoa nam o vi tri bat ky
EXPLAIN
SELECT *
FROM SACH
WHERE TenSach LIKE '%MySQL%';

Bước 2: Tạo Index
CREATE INDEX IDX_SACH_TenSach
ON SACH (TenSach);

Bước 3: Kiểm tra Index vừa tạo
SHOW INDEX FROM SACH;

Bước 4: Cập nhật thống kê và chạy lại EXPLAIN
ANALYZE TABLE SACH;

Sau đó:
EXPLAIN
SELECT *
FROM SACH
WHERE TenSach = 'Đắc Nhân Tâm';

EXPLAIN
SELECT *
FROM SACH
WHERE TenSach LIKE 'Đắc%';

EXPLAIN
SELECT *
FROM SACH
WHERE TenSach LIKE '%MySQL%';




#VI. Triển khai Index thứ hai – IDX_PM_HanTra
7A.3.8. Xây dựng Index hỗ trợ tra cứu hạn trả
Bước 1: Kiểm tra trước khi tạo Index

EXPLAIN
SELECT
    MaPhieu,
    MaDocGia,
    NgayMuon,
    HanTra
FROM PHIEUMUON
WHERE HanTra < CURDATE()
ORDER BY HanTra;

Tiếp theo, kiểm tra truy vấn kết hợp với bảng CHITIETMUON:
EXPLAIN
SELECT
    pm.MaPhieu,
    pm.MaDocGia,
    pm.HanTra,
    ct.MaCuonSach
FROM PHIEUMUON pm
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE pm.HanTra < CURDATE()
    AND ct.NgayTra IS NULL;

Bước 2: Tạo Index
CREATE INDEX IDX_PM_HanTra
ON PHIEUMUON (HanTra);

Bước 3: Kiểm tra kết quả
SHOW INDEX FROM PHIEUMUON;

ANALYZE TABLE PHIEUMUON;

Bước 4: Kiểm tra sau khi tạo Index
EXPLAIN
SELECT
    MaPhieu,
    MaDocGia,
    NgayMuon,
    HanTra
FROM PHIEUMUON
WHERE HanTra < CURDATE()
ORDER BY HanTra;

EXPLAIN
SELECT
    pm.MaPhieu,
    pm.MaDocGia,
    pm.HanTra,
    ct.MaCuonSach
FROM PHIEUMUON pm
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE pm.HanTra < CURDATE()
    AND ct.NgayTra IS NULL;

Bước 5: Kiểm tra truy vấn theo khoảng thời gian
EXPLAIN
SELECT
    MaPhieu,
    MaDocGia,
    HanTra
FROM PHIEUMUON
WHERE HanTra BETWEEN '2026-12-01'
                 AND '2026-12-31'
ORDER BY HanTra;



#VII. Triển khai Index thứ ba – IDX_CTM_CuonSach_NgayTra
7A.3.9. Xây dựng Composite Index
Bước 1: Phân tích nghiệp vụ
SELECT *
FROM CHITIETMUON
WHERE MaCuonSach = 'CS001'
    AND NgayTra IS NULL;

Bước 2: Kiểm tra Index hiện tại
SHOW INDEX FROM CHITIETMUON;

Bước 3: Kiểm tra EXPLAIN trước khi tạo
EXPLAIN
SELECT *
FROM CHITIETMUON
WHERE MaCuonSach = 'CS001'
    AND NgayTra IS NULL;

Tiếp theo, sử dụng truy vấn Q26 đã xây dựng:
EXPLAIN
SELECT
    cs.MaCuonSach,
    s.MaSach,
    s.TenSach,
    tl.TenTheLoai,
    cs.TinhTrangVatLy
FROM CUONSACH cs
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
INNER JOIN THELOAI tl
    ON s.MaTheLoai = tl.MaTheLoai
WHERE cs.TinhTrangVatLy = 'Tot'
    AND NOT EXISTS (
        SELECT 1
        FROM CHITIETMUON ct
        WHERE ct.MaCuonSach = cs.MaCuonSach
            AND ct.NgayTra IS NULL
    )
ORDER BY cs.MaCuonSach;

Bước 4: Tạo Composite Index
CREATE INDEX IDX_CTM_CuonSach_NgayTra
ON CHITIETMUON (MaCuonSach, NgayTra);

Bước 6: Kiểm tra sau khi tạo Index
SHOW INDEX FROM CHITIETMUON;

ANALYZE TABLE CHITIETMUON;

EXPLAIN
SELECT *
FROM CHITIETMUON
WHERE MaCuonSach = 'CS001'
    AND NgayTra IS NULL;

Sau đó, chạy lại EXPLAIN của truy vấn Q26 để so sánh.



#7A.3.10. Xử lý Index dư thừa
Bước 1: Kiểm tra bằng sys schema
SELECT
    table_name,
    redundant_index_name,
    redundant_index_columns,
    dominant_index_name,
    dominant_index_columns
FROM sys.schema_redundant_indexes
WHERE table_schema = DATABASE();

Bước 2: Kiểm tra cấu trúc thực tế
SHOW CREATE TABLE CHITIETMUON;

SHOW INDEX FROM CHITIETMUON;

Bước 3: Loại bỏ Index cũ nếu vẫn còn
ALTER TABLE CHITIETMUON
DROP INDEX FK_CTM_CUONSACH;

Bước 4: Xác nhận khóa ngoại vẫn tồn tại
SELECT
    TABLE_NAME,
    CONSTRAINT_NAME,
    COLUMN_NAME,
    REFERENCED_TABLE_NAME,
    REFERENCED_COLUMN_NAME
FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'chitietmuon'
    AND REFERENCED_TABLE_NAME IS NOT NULL;


#VIII. Triển khai Index thứ tư – UQ_CTM_DangMuon
7A.3.11. Xây dựng Functional Unique Index
Kiểm tra dữ liệu trước khi tạo Index
SELECT
    MaCuonSach,
    COUNT(*) AS SoLuotDangMuon
FROM CHITIETMUON
WHERE NgayTra IS NULL
GROUP BY MaCuonSach
HAVING COUNT(*) > 1;

Tạo Functional Unique Index
CREATE UNIQUE INDEX UQ_CTM_DangMuon
ON CHITIETMUON (
    (
        CASE
            WHEN NgayTra IS NULL
                THEN MaCuonSach
            ELSE NULL
        END
    )
);


Kiểm tra Index vừa tạo
SHOW INDEX FROM CHITIETMUON;

Hoặc:
SELECT
    TABLE_NAME,
    INDEX_NAME,
    NON_UNIQUE,
    COLUMN_NAME,
    EXPRESSION
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
    AND INDEX_NAME = 'UQ_CTM_DangMuon';