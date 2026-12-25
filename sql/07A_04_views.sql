-- ==================================================
-- DU AN: QUAN LY THU VIEN MINI
-- BUOC 7A.4: XAY DUNG VIEW
-- DBMS: MySQL 8.0.43
-- ==================================================

USE QuanLyThuVienMini;

#Kiểm tra trước khi tạo View

#Kiểm tra database đang sử dụng
SELECT
    VERSION() AS MySQLVersion,
    DATABASE() AS CurrentDatabase,
    CURRENT_USER() AS CurrentUser;

#Kiểm tra các View hiện có
SELECT
    TABLE_NAME AS TenView,
    IS_UPDATABLE,
    CHECK_OPTION,
    SECURITY_TYPE
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME;

#Kiểm tra số lượng bảng và View
SELECT
    TABLE_TYPE,
    COUNT(*) AS SoLuong
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = DATABASE()
GROUP BY TABLE_TYPE;

#Kiểm tra các Index liên quan
SELECT
    TABLE_NAME,
    INDEX_NAME,
    SEQ_IN_INDEX,
    COLUMN_NAME,
    NON_UNIQUE
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
    AND INDEX_NAME IN (
        'IDX_SACH_TenSach',
        'IDX_PM_HanTra',
        'IDX_CTM_CuonSach_NgayTra',
        'UQ_CTM_DangMuon'
    )
ORDER BY
    TABLE_NAME,
    INDEX_NAME,
    SEQ_IN_INDEX;



#Triển khai View thứ nhất – VW_SachCoSan
#Xây dựng View
-- ==================================================
-- VIEW 01: VW_SachCoSan
-- Danh sach cuon sach co san de cho muon
-- ==================================================

CREATE OR REPLACE VIEW VW_SachCoSan AS
SELECT
    cs.MaCuonSach,
    s.MaSach,
    s.TenSach,
    tl.TenTheLoai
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
    );


#Kiểm tra kết quả View
#Hiển thị toàn bộ sách có sẵn
SELECT *
FROM VW_SachCoSan
ORDER BY MaCuonSach;

#Đếm tổng số cuốn sách có sẵn
SELECT
    COUNT(*) AS SoCuonSachCoSan
FROM VW_SachCoSan;

#Tìm sách có sẵn theo đầu sách
SELECT *
FROM VW_SachCoSan
WHERE MaSach = 'S002'
ORDER BY MaCuonSach;

#Tìm sách có sẵn theo thể loại
SELECT *
FROM VW_SachCoSan
WHERE TenTheLoai = 'Thiếu nhi'
ORDER BY MaCuonSach;

#Thống kê số sách có sẵn theo đầu sách
SELECT
    MaSach,
    TenSach,
    COUNT(*) AS SoCuonCoSan
FROM VW_SachCoSan
GROUP BY MaSach, TenSach
ORDER BY SoCuonCoSan DESC, MaSach;

#hiển thị cả những đầu sách không còn cuốn nào có sẵn
SELECT
    s.MaSach,
    s.TenSach,
    COUNT(v.MaCuonSach) AS SoCuonCoSan
FROM SACH s
LEFT JOIN VW_SachCoSan v
    ON s.MaSach = v.MaSach
GROUP BY s.MaSach, s.TenSach
ORDER BY s.MaSach;


#Triển khai View thứ hai – VW_SachQuaHan
#Xây dựng View
-- ==================================================
-- VIEW 02: VW_SachQuaHan
-- Danh sach sach dang muon qua han
-- ==================================================

CREATE OR REPLACE VIEW VW_SachQuaHan AS
SELECT
    pm.MaPhieu,
    dg.MaDocGia,
    dg.HoTen,
    dg.SoDienThoai,
    s.TenSach,
    cs.MaCuonSach,
    pm.HanTra,
    DATEDIFF(
        CURDATE(),
        pm.HanTra
    ) AS SoNgayQuaHan
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
INNER JOIN DOCGIA dg
    ON pm.MaDocGia = dg.MaDocGia
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
WHERE ct.NgayTra IS NULL
    AND pm.HanTra < CURDATE();


#Kiểm tra kết quả View
#Kiểm tra ngày hiện tại của MySQL
SELECT CURDATE() AS NgayHienTai;

#Hiển thị toàn bộ sách quá hạn
SELECT *
FROM VW_SachQuaHan
ORDER BY SoNgayQuaHan DESC, MaCuonSach;

#Thống kê tổng số sách, phiếu và độc giả quá hạn
SELECT
    COUNT(*) AS SoCuonSachQuaHan,
    COUNT(DISTINCT MaPhieu) AS SoPhieuQuaHan,
    COUNT(DISTINCT MaDocGia) AS SoDocGiaQuaHan
FROM VW_SachQuaHan;

#Tra cứu sách quá hạn của một độc giả
SELECT *
FROM VW_SachQuaHan
WHERE MaDocGia = 'DG003'
ORDER BY SoNgayQuaHan DESC, MaCuonSach;

#Tra cứu các cuốn sách quá hạn từ 7 ngày trở lên
SELECT *
FROM VW_SachQuaHan
WHERE SoNgayQuaHan >= 7
ORDER BY SoNgayQuaHan DESC, MaCuonSach;

#Thống kê sách quá hạn theo độc giả
SELECT
    MaDocGia,
    HoTen,
    SoDienThoai,
    COUNT(*) AS SoCuonQuaHan,
    MAX(SoNgayQuaHan) AS QuaHanLauNhat
FROM VW_SachQuaHan
GROUP BY
    MaDocGia,
    HoTen,
    SoDienThoai
ORDER BY SoCuonQuaHan DESC, MaDocGia;


#Triển khai View thứ ba – VW_ThongKeLuotMuon
#Xây dựng View
-- ==================================================
-- VIEW 03: VW_ThongKeLuotMuon
-- Thong ke tong so luot muon theo dau sach
-- ==================================================

CREATE OR REPLACE VIEW VW_ThongKeLuotMuon AS
SELECT
    s.MaSach,
    s.TenSach,
    COUNT(ct.MaChiTiet) AS SoLuotMuon
FROM SACH s
LEFT JOIN CUONSACH cs
    ON s.MaSach = cs.MaSach
LEFT JOIN CHITIETMUON ct
    ON cs.MaCuonSach = ct.MaCuonSach
GROUP BY
    s.MaSach,
    s.TenSach;

#Kiểm tra kết quả View
#Hiển thị thống kê toàn bộ đầu sách
SELECT *
FROM VW_ThongKeLuotMuon
ORDER BY SoLuotMuon DESC, MaSach;

#Kiểm tra tổng số lượt mượn
SELECT
    SUM(SoLuotMuon) AS TongSoLuotMuon
FROM VW_ThongKeLuotMuon;

#Lấy ba đầu sách có lượt mượn cao nhất
SELECT *
FROM VW_ThongKeLuotMuon
ORDER BY SoLuotMuon DESC, MaSach
LIMIT 3;

#Tìm tất cả đầu sách đồng hạng cao nhất
SELECT *
FROM VW_ThongKeLuotMuon
WHERE SoLuotMuon = (
    SELECT MAX(SoLuotMuon)
    FROM VW_ThongKeLuotMuon
)
ORDER BY MaSach;

#Tìm đầu sách chưa từng được mượn
SELECT *
FROM VW_ThongKeLuotMuon
WHERE SoLuotMuon = 0
ORDER BY MaSach;

#Xếp hạng đầu sách
SELECT
    MaSach,
    TenSach,
    SoLuotMuon,
    DENSE_RANK() OVER (
        ORDER BY SoLuotMuon DESC
    ) AS XepHang
FROM VW_ThongKeLuotMuon
ORDER BY XepHang, MaSach;

#Kiểm tra cấu trúc các View trong MySQL Workbench