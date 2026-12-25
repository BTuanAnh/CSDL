-- ==================================================
-- DU AN: QUAN LY THU VIEN MINI
-- BUOC 7A.2: XAY DUNG CAC TRUY VAN SQL NGHIEP VU
-- DBMS: MySQL 8.0.43
-- ==================================================

USE QuanLyThuVienMini;

#Nhóm 1 – Truy vấn SQL cơ bản
#Truy vấn 01. Liệt kê danh sách đầu sách

-- Q01: Danh sach dau sach
SELECT
    MaSach,
    TenSach,
    ISBN,
    NamXuatBan,
    NhaXuatBan,
    LanTaiBan
FROM SACH
ORDER BY TenSach ASC;

#Truy vấn 02. Liệt kê danh sách độc giả
-- Q02: Danh sach doc gia
SELECT
    MaDocGia,
    HoTen,
    NgaySinh,
    GioiTinh,
    SoDienThoai,
    Email,
    DiaChi
FROM DOCGIA
ORDER BY HoTen ASC;

#Truy vấn 03. Tìm kiếm đầu sách theo từ khóa
-- Q03: Tim kiem sach theo tu khoa
SELECT
    MaSach,
    TenSach,
    ISBN,
    NhaXuatBan
FROM SACH
WHERE TenSach LIKE '%MySQL%'
ORDER BY TenSach;

#Truy vấn 04. Liệt kê các cuốn sách có tình trạng vật lý tốt
-- Q04: Cuon sach co tinh trang vat ly tot
SELECT
    MaCuonSach,
    MaSach,
    NgayNhap,
    TinhTrangVatLy
FROM CUONSACH
WHERE TinhTrangVatLy = 'Tot'
ORDER BY MaCuonSach;

#Truy vấn 05. Liệt kê các quốc tịch của tác giả
-- Q05: Danh sach quoc tich cua tac gia
SELECT DISTINCT
    QuocTich
FROM TACGIA
WHERE QuocTich IS NOT NULL
ORDER BY QuocTich;

#Truy vấn 06. Liệt kê các tài khoản đang hoạt động
-- Q06: Tai khoan dang hoat dong
SELECT
    MaTaiKhoan,
    MaNhanVien,
    TenDangNhap,
    VaiTro,
    TrangThai,
    NgayTao
FROM TAIKHOAN
WHERE TrangThai = 'HoatDong'
ORDER BY VaiTro, TenDangNhap;








#Nhóm 2 – Truy vấn kết hợp nhiều bảng

#Truy vấn 07. Liệt kê đầu sách và thể loại tương ứng
-- Q07: Dau sach va the loai
SELECT
    s.MaSach,
    s.TenSach,
    tl.MaTheLoai,
    tl.TenTheLoai
FROM SACH s
INNER JOIN THELOAI tl
    ON s.MaTheLoai = tl.MaTheLoai
ORDER BY tl.TenTheLoai, s.TenSach;

#Truy vấn 08. Liệt kê đầu sách và tác giả
-- Q08: Dau sach va tac gia
SELECT
    s.MaSach,
    s.TenSach,
    tg.MaTacGia,
    tg.TenTacGia
FROM SACH s
INNER JOIN SACH_TACGIA stg
    ON s.MaSach = stg.MaSach
INNER JOIN TACGIA tg
    ON stg.MaTacGia = tg.MaTacGia
ORDER BY s.MaSach, tg.TenTacGia;

#Truy vấn 09. Hiển thị thông tin đầy đủ của đầu sách
-- Q09: Thong tin tong hop cua dau sach
SELECT
    s.MaSach,
    s.TenSach,
    s.ISBN,
    s.NamXuatBan,
    s.NhaXuatBan,
    tl.TenTheLoai,
    GROUP_CONCAT(
        DISTINCT tg.TenTacGia
        ORDER BY tg.TenTacGia
        SEPARATOR ', '
    ) AS DanhSachTacGia
FROM SACH s
INNER JOIN THELOAI tl
    ON s.MaTheLoai = tl.MaTheLoai
LEFT JOIN SACH_TACGIA stg
    ON s.MaSach = stg.MaSach
LEFT JOIN TACGIA tg
    ON stg.MaTacGia = tg.MaTacGia
GROUP BY
    s.MaSach,
    s.TenSach,
    s.ISBN,
    s.NamXuatBan,
    s.NhaXuatBan,
    tl.TenTheLoai
ORDER BY s.MaSach;

#Truy vấn 10. Liệt kê cuốn sách và thông tin đầu sách
-- Q10: Cuon sach va dau sach tuong ung
SELECT
    cs.MaCuonSach,
    s.MaSach,
    s.TenSach,
    cs.NgayNhap,
    cs.TinhTrangVatLy
FROM CUONSACH cs
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
ORDER BY cs.MaCuonSach;

#Truy vấn 11. Liệt kê phiếu mượn cùng độc giả và nhân viên
-- Q11: Thong tin phieu muon
SELECT
    pm.MaPhieu,
    dg.MaDocGia,
    dg.HoTen AS TenDocGia,
    nv.MaNhanVien,
    nv.HoTen AS TenNhanVien,
    pm.NgayMuon,
    pm.HanTra
FROM PHIEUMUON pm
INNER JOIN DOCGIA dg
    ON pm.MaDocGia = dg.MaDocGia
INNER JOIN NHANVIEN nv
    ON pm.MaNhanVien = nv.MaNhanVien
ORDER BY pm.NgayMuon DESC, pm.MaPhieu;

#Truy vấn 12. Liệt kê chi tiết các phiếu mượn
-- Q12: Chi tiet cac phieu muon
SELECT
    pm.MaPhieu,
    ct.MaChiTiet,
    cs.MaCuonSach,
    s.TenSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra,
    ct.TinhTrangLucTra
FROM PHIEUMUON pm
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
ORDER BY pm.MaPhieu, ct.MaChiTiet;

#Truy vấn 13. Tra cứu lịch sử mượn sách của độc giả
-- Q13: Lich su muon sach cua doc gia DG001
SELECT
    dg.MaDocGia,
    dg.HoTen,
    pm.MaPhieu,
    ct.MaChiTiet,
    cs.MaCuonSach,
    s.TenSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra
FROM DOCGIA dg
INNER JOIN PHIEUMUON pm
    ON dg.MaDocGia = pm.MaDocGia
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
WHERE dg.MaDocGia = 'DG001'
ORDER BY pm.NgayMuon DESC, ct.MaChiTiet;

#Truy vấn 14. Liệt kê nhân viên và thông tin tài khoản
-- Q14: Nhan vien va tai khoan
SELECT
    nv.MaNhanVien,
    nv.HoTen,
    nv.Email,
    tk.MaTaiKhoan,
    tk.TenDangNhap,
    tk.VaiTro,
    tk.TrangThai,
    tk.NgayTao
FROM NHANVIEN nv
LEFT JOIN TAIKHOAN tk
    ON nv.MaNhanVien = tk.MaNhanVien
ORDER BY nv.MaNhanVien;


#Nhóm 3 – Truy vấn thống kê và tổng hợp

#Truy vấn 15. Thống kê số lượng đầu sách theo thể loại
-- Q15: Thong ke dau sach theo the loai
SELECT
    tl.MaTheLoai,
    tl.TenTheLoai,
    COUNT(s.MaSach) AS SoLuongDauSach
FROM THELOAI tl
LEFT JOIN SACH s
    ON tl.MaTheLoai = s.MaTheLoai
GROUP BY
    tl.MaTheLoai,
    tl.TenTheLoai
ORDER BY SoLuongDauSach DESC, tl.MaTheLoai;

#Truy vấn 16. Thống kê số lượng cuốn sách theo đầu sách
-- Q16: Thong ke cuon sach theo dau sach
SELECT
    s.MaSach,
    s.TenSach,
    COUNT(cs.MaCuonSach) AS TongSoCuon
FROM SACH s
LEFT JOIN CUONSACH cs
    ON s.MaSach = cs.MaSach
GROUP BY
    s.MaSach,
    s.TenSach
ORDER BY TongSoCuon DESC, s.MaSach;

#Truy vấn 17. Thống kê tình trạng vật lý của sách
-- Q17: Thong ke tinh trang vat ly
SELECT
    COUNT(*) AS TongSoCuon,
    SUM(
        CASE WHEN TinhTrangVatLy = 'Tot'
        THEN 1 ELSE 0 END
    ) AS SoCuonTot,
    SUM(
        CASE WHEN TinhTrangVatLy = 'HuHong'
        THEN 1 ELSE 0 END
    ) AS SoCuonHuHong,
    SUM(
        CASE WHEN TinhTrangVatLy = 'Mat'
        THEN 1 ELSE 0 END
    ) AS SoCuonMat
FROM CUONSACH;

#Truy vấn 18. Thống kê số lượt mượn theo đầu sách
-- Q18: Thong ke luot muon theo dau sach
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
    s.TenSach
ORDER BY SoLuotMuon DESC, s.MaSach;

#Truy vấn 19. Thống kê độc giả đã mượn từ hai cuốn sách trở lên
-- Q19: Doc gia co tu hai luot muon tro len
SELECT
    dg.MaDocGia,
    dg.HoTen,
    COUNT(DISTINCT pm.MaPhieu) AS SoPhieuMuon,
    COUNT(ct.MaChiTiet) AS SoLuotMuon
FROM DOCGIA dg
INNER JOIN PHIEUMUON pm
    ON dg.MaDocGia = pm.MaDocGia
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
GROUP BY
    dg.MaDocGia,
    dg.HoTen
HAVING COUNT(ct.MaChiTiet) >= 2
ORDER BY SoLuotMuon DESC, dg.MaDocGia;

#Truy vấn 20. Thống kê thời gian mượn sách thực tế
-- Q20: Thong ke thoi gian muon sach
SELECT
    COUNT(*) AS SoLuotDaTra,
    MIN(
        DATEDIFF(ct.NgayTra, pm.NgayMuon)
    ) AS SoNgayMuonNganNhat,
    MAX(
        DATEDIFF(ct.NgayTra, pm.NgayMuon)
    ) AS SoNgayMuonDaiNhat,
    ROUND(
        AVG(DATEDIFF(ct.NgayTra, pm.NgayMuon)),
        2
    ) AS SoNgayMuonTrungBinh
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.NgayTra IS NOT NULL;


#Nhóm 4 – Truy vấn SQL nâng cao

#Truy vấn 21. Tìm độc giả chưa từng lập phiếu mượn
-- Q21: Doc gia chua tung muon sach
SELECT
    dg.MaDocGia,
    dg.HoTen,
    dg.SoDienThoai,
    dg.Email
FROM DOCGIA dg
WHERE NOT EXISTS (
    SELECT 1
    FROM PHIEUMUON pm
    WHERE pm.MaDocGia = dg.MaDocGia
)
ORDER BY dg.MaDocGia;

#Truy vấn 22. Tìm đầu sách chưa từng được mượn
-- Q22: Dau sach chua tung duoc muon
SELECT
    s.MaSach,
    s.TenSach
FROM SACH s
WHERE NOT EXISTS (
    SELECT 1
    FROM CUONSACH cs
    INNER JOIN CHITIETMUON ct
        ON cs.MaCuonSach = ct.MaCuonSach
    WHERE cs.MaSach = s.MaSach
)
ORDER BY s.MaSach;

#Truy vấn 23. Tìm đầu sách có số lượt mượn cao hơn mức trung bình
-- Q23: Dau sach co luot muon tren trung binh
WITH ThongKeMuon AS (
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
        s.TenSach
)
SELECT
    MaSach,
    TenSach,
    SoLuotMuon
FROM ThongKeMuon
WHERE SoLuotMuon > (
    SELECT AVG(SoLuotMuon)
    FROM ThongKeMuon
)
ORDER BY SoLuotMuon DESC, MaSach;

#Truy vấn 24. Xếp hạng đầu sách theo số lượt mượn
-- Q24: Xep hang dau sach theo luot muon
WITH ThongKeMuon AS (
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
        s.TenSach
)
SELECT
    MaSach,
    TenSach,
    SoLuotMuon,
    DENSE_RANK() OVER (
        ORDER BY SoLuotMuon DESC
    ) AS XepHang
FROM ThongKeMuon
ORDER BY XepHang, MaSach;

#Truy vấn 25. Thống kê hiệu quả xử lý phiếu mượn của nhân viên
-- Q25: Thong ke nghiep vu theo nhan vien
SELECT
    nv.MaNhanVien,
    nv.HoTen,
    COUNT(DISTINCT pm.MaPhieu) AS TongPhieuMuon,
    COUNT(ct.MaChiTiet) AS TongLuotMuon,

    SUM(
        CASE
            WHEN ct.MaChiTiet IS NOT NULL
                AND ct.NgayTra IS NULL
            THEN 1 ELSE 0
        END
    ) AS DangMuon,

    SUM(
        CASE
            WHEN ct.NgayTra IS NOT NULL
            THEN 1 ELSE 0
        END
    ) AS DaTra,

    SUM(
        CASE
            WHEN ct.MaChiTiet IS NOT NULL
                AND ct.NgayTra IS NULL
                AND pm.HanTra < CURDATE()
            THEN 1 ELSE 0
        END
    ) AS QuaHan

FROM NHANVIEN nv
LEFT JOIN PHIEUMUON pm
    ON nv.MaNhanVien = pm.MaNhanVien
LEFT JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
GROUP BY
    nv.MaNhanVien,
    nv.HoTen
ORDER BY TongPhieuMuon DESC, nv.MaNhanVien;


#Nhóm 5 – Truy vấn nghiệp vụ mượn, trả sách

#Truy vấn 26. Liệt kê các cuốn sách có sẵn để cho mượn
-- Q26: Danh sach cuon sach co san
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

#Truy vấn 27. Liệt kê các cuốn sách đang được mượn
-- Q27: Danh sach sach dang duoc muon
SELECT
    pm.MaPhieu,
    ct.MaChiTiet,
    dg.MaDocGia,
    dg.HoTen AS TenDocGia,
    cs.MaCuonSach,
    s.TenSach,
    pm.NgayMuon,
    pm.HanTra,
    DATEDIFF(
        pm.HanTra,
        CURDATE()
    ) AS SoNgayConLai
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
ORDER BY pm.HanTra ASC, ct.MaChiTiet;

#Truy vấn 28. Liệt kê các cuốn sách đang mượn quá hạn
-- Q28: Danh sach sach muon qua han
SELECT
    pm.MaPhieu,
    ct.MaChiTiet,
    dg.MaDocGia,
    dg.HoTen,
    dg.SoDienThoai,
    cs.MaCuonSach,
    s.TenSach,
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
    AND pm.HanTra < CURDATE()
ORDER BY SoNgayQuaHan DESC, ct.MaChiTiet;

#Truy vấn 29. Xác định trạng thái của từng phiếu mượn
-- Q29: Xac dinh trang thai phieu muon
SELECT
    pm.MaPhieu,
    dg.HoTen AS TenDocGia,
    pm.NgayMuon,
    pm.HanTra,

    COUNT(ct.MaChiTiet) AS TongSoCuon,

    COUNT(ct.NgayTra) AS SoCuonDaTra,

    COUNT(ct.MaChiTiet)
        - COUNT(ct.NgayTra) AS SoCuonChuaTra,

    CASE
        WHEN COUNT(ct.MaChiTiet) = 0
            THEN 'ChuaCoChiTiet'

        WHEN COUNT(ct.NgayTra)
            = COUNT(ct.MaChiTiet)
            THEN 'DaTra'

        WHEN pm.HanTra < CURDATE()
            THEN 'QuaHan'

        WHEN COUNT(ct.NgayTra) > 0
            THEN 'TraMotPhan'

        ELSE 'DangMuon'
    END AS TrangThaiPhieu

FROM PHIEUMUON pm
INNER JOIN DOCGIA dg
    ON pm.MaDocGia = dg.MaDocGia
LEFT JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
GROUP BY
    pm.MaPhieu,
    dg.HoTen,
    pm.NgayMuon,
    pm.HanTra
ORDER BY pm.MaPhieu;

#Truy vấn 30. Thống kê tổng thể tình trạng sử dụng sách trong thư viện
-- Q30: Thong ke tong the tinh trang su dung sach
WITH TrangThaiCuonSach AS (
    SELECT
        cs.MaCuonSach,

        CASE
            WHEN EXISTS (
                SELECT 1
                FROM CHITIETMUON ct
                WHERE ct.MaCuonSach = cs.MaCuonSach
                    AND ct.NgayTra IS NULL
            ) THEN 'DangMuon'

            WHEN cs.TinhTrangVatLy = 'HuHong'
                THEN 'HuHong'

            WHEN cs.TinhTrangVatLy = 'Mat'
                THEN 'Mat'

            WHEN cs.TinhTrangVatLy = 'Tot'
                THEN 'CoSan'

            ELSE 'Khac'
        END AS TrangThai

    FROM CUONSACH cs
)
SELECT
    COUNT(*) AS TongSoCuon,

    COALESCE(SUM(
        CASE WHEN TrangThai = 'CoSan'
        THEN 1 ELSE 0 END
    ), 0) AS SoCuonCoSan,

    COALESCE(SUM(
        CASE WHEN TrangThai = 'DangMuon'
        THEN 1 ELSE 0 END
    ), 0) AS SoCuonDangMuon,

    COALESCE(SUM(
        CASE WHEN TrangThai = 'HuHong'
        THEN 1 ELSE 0 END
    ), 0) AS SoCuonHuHong,

    COALESCE(SUM(
        CASE WHEN TrangThai = 'Mat'
        THEN 1 ELSE 0 END
    ), 0) AS SoCuonMat,

    COALESCE(SUM(
        CASE WHEN TrangThai = 'Khac'
        THEN 1 ELSE 0 END
    ), 0) AS SoCuonKhac

FROM TrangThaiCuonSach;