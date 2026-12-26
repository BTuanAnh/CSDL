USE QuanLyThuVienMini;

SELECT
    TABLE_NAME,
    ENGINE,
    TABLE_COLLATION
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_TYPE = 'BASE TABLE'
ORDER BY TABLE_NAME;


SELECT
    TABLE_NAME,
    COUNT(*) AS SoThuocTinh
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
GROUP BY TABLE_NAME
ORDER BY TABLE_NAME;


SELECT
    CONSTRAINT_TYPE,
    COUNT(*) AS SoLuong
FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = DATABASE()
GROUP BY CONSTRAINT_TYPE
ORDER BY CONSTRAINT_TYPE;


SELECT
    TABLE_NAME AS BangCon,
    COLUMN_NAME AS KhoaNgoai,
    CONSTRAINT_NAME,
    REFERENCED_TABLE_NAME AS BangCha,
    REFERENCED_COLUMN_NAME AS CotThamChieu
FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE()
    AND REFERENCED_TABLE_NAME IS NOT NULL
ORDER BY TABLE_NAME, COLUMN_NAME;


SELECT
    TABLE_NAME,
    INDEX_NAME,
    NON_UNIQUE,
    SEQ_IN_INDEX,
    COLUMN_NAME,
    EXPRESSION,
    INDEX_TYPE
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY
    TABLE_NAME,
    INDEX_NAME,
    SEQ_IN_INDEX;


SELECT 'Tables' AS ObjectType, COUNT(*) AS Total
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_TYPE = 'BASE TABLE'

UNION ALL

SELECT 'Views', COUNT(*)
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = DATABASE()

UNION ALL

SELECT 'Functions', COUNT(*)
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'FUNCTION'

UNION ALL

SELECT 'Triggers', COUNT(*)
FROM INFORMATION_SCHEMA.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()

UNION ALL

SELECT 'Stored Procedures', COUNT(*)
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'PROCEDURE';


SELECT 'DOCGIA' AS TenBang, COUNT(*) AS SoBanGhi
FROM DOCGIA
UNION ALL
SELECT 'NHANVIEN', COUNT(*) FROM NHANVIEN
UNION ALL
SELECT 'SACH', COUNT(*) FROM SACH
UNION ALL
SELECT 'CUONSACH', COUNT(*) FROM CUONSACH
UNION ALL
SELECT 'TACGIA', COUNT(*) FROM TACGIA
UNION ALL
SELECT 'THELOAI', COUNT(*) FROM THELOAI
UNION ALL
SELECT 'SACH_TACGIA', COUNT(*) FROM SACH_TACGIA
UNION ALL
SELECT 'PHIEUMUON', COUNT(*) FROM PHIEUMUON
UNION ALL
SELECT 'CHITIETMUON', COUNT(*) FROM CHITIETMUON
UNION ALL
SELECT 'TAIKHOAN', COUNT(*) FROM TAIKHOAN;



# Kiểm tra 1: Một cuốn sách đang được mượn đồng thời nhiều lần
SELECT
    MaCuonSach,
    COUNT(*) AS SoLuotDangMuon
FROM CHITIETMUON
WHERE NgayTra IS NULL
GROUP BY MaCuonSach
HAVING COUNT(*) > 1;

# Kiểm tra 2: Cuốn sách bị hư hỏng hoặc mất nhưng vẫn đang được mượn
SELECT
    ct.MaChiTiet,
    ct.MaPhieu,
    cs.MaCuonSach,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.NgayTra IS NULL
    AND cs.TinhTrangVatLy <> 'Tot';

# Kiểm tra 3: Hạn trả nhỏ hơn ngày mượn
SELECT *
FROM PHIEUMUON
WHERE HanTra < NgayMuon;

# Kiểm tra 4: Ngày trả không hợp lệ
SELECT
    ct.MaChiTiet,
    ct.MaPhieu,
    pm.NgayMuon,
    ct.NgayTra
FROM CHITIETMUON ct
JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.NgayTra IS NOT NULL
    AND (
        ct.NgayTra < pm.NgayMuon
        OR ct.NgayTra > CURDATE()
    );

# Kiểm tra 5: Thông tin trả sách không đồng nhất
SELECT *
FROM CHITIETMUON
WHERE
    (NgayTra IS NULL
        AND TinhTrangLucTra IS NOT NULL)
    OR
    (NgayTra IS NOT NULL
        AND TinhTrangLucTra IS NULL);

# Kiểm tra 6: Phiếu mượn không có chi tiết mượn
SELECT
    pm.MaPhieu,
    pm.MaDocGia,
    pm.NgayMuon
FROM PHIEUMUON pm
LEFT JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE ct.MaChiTiet IS NULL;

# Kiểm tra 7: Đầu sách không có tác giả
SELECT
    s.MaSach,
    s.TenSach
FROM SACH s
LEFT JOIN SACH_TACGIA stg
    ON s.MaSach = stg.MaSach
WHERE stg.MaTacGia IS NULL;

# Kiểm tra 8: Ngày mượn trước ngày nhập sách
SELECT
    ct.MaChiTiet,
    cs.MaCuonSach,
    cs.NgayNhap,
    pm.NgayMuon
FROM CHITIETMUON ct
JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE pm.NgayMuon < cs.NgayNhap;

# Kiểm tra 9: Số lượng tài khoản ADMIN
SELECT COUNT(*) AS SoTaiKhoanAdmin
FROM TAIKHOAN
WHERE VaiTro = 'ADMIN';















#Kiểm tra thông tin môi trường
USE quanlythuvienmini;

SELECT
    DATABASE() AS DatabaseName,
    VERSION() AS MySQLVersion,
    CURRENT_USER() AS CurrentUser,
    NOW() AS AuditTime,
    @@character_set_database AS CharacterSet,
    @@collation_database AS Collation,
    @@transaction_isolation AS IsolationLevel,
    @@sql_mode AS SQLMode;


#Kiểm tra tổng số đối tượng SQL
SELECT 'TABLE' AS ObjectType, COUNT(*) AS Total
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_TYPE = 'BASE TABLE'

UNION ALL

SELECT 'VIEW', COUNT(*)
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = DATABASE()

UNION ALL

SELECT 'FUNCTION', COUNT(*)
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
  AND ROUTINE_TYPE = 'FUNCTION'

UNION ALL

SELECT 'PROCEDURE', COUNT(*)
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
  AND ROUTINE_TYPE = 'PROCEDURE'

UNION ALL

SELECT 'TRIGGER', COUNT(*)
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE();



#Kiểm tra số lượng thuộc tính
SELECT
    t.TABLE_NAME,
    COUNT(c.COLUMN_NAME) AS SoThuocTinh
FROM information_schema.TABLES t
INNER JOIN information_schema.COLUMNS c
    ON c.TABLE_SCHEMA = t.TABLE_SCHEMA
   AND c.TABLE_NAME = t.TABLE_NAME
WHERE t.TABLE_SCHEMA = DATABASE()
  AND t.TABLE_TYPE = 'BASE TABLE'
GROUP BY t.TABLE_NAME
ORDER BY t.TABLE_NAME;

SELECT COUNT(*) AS TongSoThuocTinh
FROM information_schema.COLUMNS c
INNER JOIN information_schema.TABLES t
    ON t.TABLE_SCHEMA = c.TABLE_SCHEMA
   AND t.TABLE_NAME = c.TABLE_NAME
WHERE c.TABLE_SCHEMA = DATABASE()
  AND t.TABLE_TYPE = 'BASE TABLE';



#Kiểm tra các ràng buộc toàn vẹn
SELECT
    CONSTRAINT_TYPE,
    COUNT(*) AS SoLuong
FROM information_schema.TABLE_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = DATABASE()
GROUP BY CONSTRAINT_TYPE
ORDER BY CONSTRAINT_TYPE;


SELECT
    TABLE_NAME,
    CONSTRAINT_NAME,
    CONSTRAINT_TYPE
FROM information_schema.TABLE_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = DATABASE()
ORDER BY TABLE_NAME, CONSTRAINT_TYPE;

SELECT
    TABLE_NAME,
    COLUMN_NAME,
    CONSTRAINT_NAME,
    REFERENCED_TABLE_NAME,
    REFERENCED_COLUMN_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE()
  AND REFERENCED_TABLE_NAME IS NOT NULL
ORDER BY TABLE_NAME, CONSTRAINT_NAME;




#Kiểm tra số lượng Index chính xác
SELECT
    TABLE_NAME,
    COUNT(DISTINCT INDEX_NAME) AS SoLuongIndex
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
GROUP BY TABLE_NAME
ORDER BY TABLE_NAME;

SELECT
    COUNT(DISTINCT TABLE_NAME, INDEX_NAME)
        AS TongSoIndex
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE();



SELECT
    TABLE_NAME,
    INDEX_NAME,
    NON_UNIQUE,
    SEQ_IN_INDEX,
    COLUMN_NAME,
    EXPRESSION,
    INDEX_TYPE
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY
    TABLE_NAME,
    INDEX_NAME,
    SEQ_IN_INDEX;



#Kiểm tra Storage Engine
SELECT
    TABLE_NAME,
    ENGINE,
    TABLE_COLLATION
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY TABLE_NAME;





#Kiểm tra tính toàn vẹn dữ liệu
#Kiểm tra số lượng bản ghi
SELECT 'TACGIA' AS TenBang, COUNT(*) AS SoBanGhi
FROM TACGIA
UNION ALL
SELECT 'THELOAI', COUNT(*) FROM THELOAI
UNION ALL
SELECT 'SACH', COUNT(*) FROM SACH
UNION ALL
SELECT 'SACH_TACGIA', COUNT(*) FROM SACH_TACGIA
UNION ALL
SELECT 'CUONSACH', COUNT(*) FROM CUONSACH
UNION ALL
SELECT 'DOCGIA', COUNT(*) FROM DOCGIA
UNION ALL
SELECT 'NHANVIEN', COUNT(*) FROM NHANVIEN
UNION ALL
SELECT 'PHIEUMUON', COUNT(*) FROM PHIEUMUON
UNION ALL
SELECT 'CHITIETMUON', COUNT(*) FROM CHITIETMUON
UNION ALL
SELECT 'TAIKHOAN', COUNT(*) FROM TAIKHOAN;


#Xây dựng truy vấn kiểm tra toàn vẹn tổng hợp
WITH KiemTraToanVen AS (

    -- 01. Muon trung cuon sach
    SELECT
        'ITG01' AS MaKiemTra,
        'Muon trung cuon sach' AS NoiDung,
        COUNT(*) AS SoLoi
    FROM (
        SELECT MaCuonSach
        FROM CHITIETMUON
        WHERE NgayTra IS NULL
        GROUP BY MaCuonSach
        HAVING COUNT(*) > 1
    ) AS TrungSach

    UNION ALL

    -- 02. Sach dang muon bi hu hong hoac mat
    SELECT
        'ITG02',
        'Tinh trang sach dang muon',
        COUNT(*)
    FROM CHITIETMUON ct
    INNER JOIN CUONSACH cs
        ON cs.MaCuonSach = ct.MaCuonSach
    WHERE ct.NgayTra IS NULL
      AND cs.TinhTrangVatLy <> 'Tot'

    UNION ALL

    -- 03. Han tra truoc ngay muon
    SELECT
        'ITG03',
        'Han tra khong hop le',
        COUNT(*)
    FROM PHIEUMUON
    WHERE HanTra < NgayMuon

    UNION ALL

    -- 04. Ngay muon trong tuong lai
    SELECT
        'ITG04',
        'Ngay muon trong tuong lai',
        COUNT(*)
    FROM PHIEUMUON
    WHERE NgayMuon > CURDATE()

    UNION ALL

    -- 05. Ngay tra khong hop le
    SELECT
        'ITG05',
        'Ngay tra khong hop le',
        COUNT(*)
    FROM CHITIETMUON ct
    INNER JOIN PHIEUMUON pm
        ON pm.MaPhieu = ct.MaPhieu
    WHERE ct.NgayTra < pm.NgayMuon
       OR ct.NgayTra > CURDATE()

    UNION ALL

    -- 06. Muon truoc ngay nhap sach
    SELECT
        'ITG06',
        'Muon truoc ngay nhap sach',
        COUNT(*)
    FROM CHITIETMUON ct
    INNER JOIN PHIEUMUON pm
        ON pm.MaPhieu = ct.MaPhieu
    INNER JOIN CUONSACH cs
        ON cs.MaCuonSach = ct.MaCuonSach
    WHERE pm.NgayMuon < cs.NgayNhap

    UNION ALL

    -- 07. Thong tin tra sach khong dong nhat
    SELECT
        'ITG07',
        'Thong tin tra sach khong dong nhat',
        COUNT(*)
    FROM CHITIETMUON
    WHERE (NgayTra IS NULL
           AND TinhTrangLucTra IS NOT NULL)
       OR (NgayTra IS NOT NULL
           AND TinhTrangLucTra IS NULL)

    UNION ALL

    -- 08. Phieu muon khong co chi tiet
    SELECT
        'ITG08',
        'Phieu muon khong co chi tiet',
        COUNT(*)
    FROM PHIEUMUON pm
    WHERE NOT EXISTS (
        SELECT 1
        FROM CHITIETMUON ct
        WHERE ct.MaPhieu = pm.MaPhieu
    )

    UNION ALL

    -- 09. Dau sach khong co tac gia
    SELECT
        'ITG09',
        'Dau sach khong co tac gia',
        COUNT(*)
    FROM SACH s
    WHERE NOT EXISTS (
        SELECT 1
        FROM SACH_TACGIA stg
        WHERE stg.MaSach = s.MaSach
    )

    UNION ALL

    -- 10. So luong ADMIN khong hop le
    SELECT
        'ITG10',
        'So luong ADMIN',
        CASE
            WHEN COUNT(*) = 1 THEN 0
            ELSE 1
        END
    FROM TAIKHOAN
    WHERE VaiTro = 'ADMIN'

    UNION ALL

    -- 11. Nhan vien co nhieu tai khoan
    SELECT
        'ITG11',
        'Nhan vien co nhieu tai khoan',
        COUNT(*)
    FROM (
        SELECT MaNhanVien
        FROM TAIKHOAN
        GROUP BY MaNhanVien
        HAVING COUNT(*) > 1
    ) AS TrungTaiKhoan

    UNION ALL

    -- 12. Lich su muon chong lan
    SELECT
        'ITG12',
        'Lich su muon chong lan',
        COUNT(*)
    FROM CHITIETMUON a
    INNER JOIN CHITIETMUON b
        ON a.MaCuonSach = b.MaCuonSach
       AND a.MaChiTiet < b.MaChiTiet
    INNER JOIN PHIEUMUON pa
        ON pa.MaPhieu = a.MaPhieu
    INNER JOIN PHIEUMUON pb
        ON pb.MaPhieu = b.MaPhieu
    WHERE pa.NgayMuon <
          COALESCE(b.NgayTra, '9999-12-31')
      AND pb.NgayMuon <
          COALESCE(a.NgayTra, '9999-12-31')
)

SELECT
    MaKiemTra,
    NoiDung,
    SoLoi,
    CASE
        WHEN SoLoi = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS KetQua
FROM KiemTraToanVen
ORDER BY MaKiemTra;


