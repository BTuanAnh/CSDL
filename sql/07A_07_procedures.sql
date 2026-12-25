#Xây dựng SP_TimKiemSach
-- ==================================================
-- DU AN: QUAN LY THU VIEN MINI
-- BUOC 7A.7: XAY DUNG STORED PROCEDURE
-- DBMS: MySQL 8.0.43
-- ==================================================

-- PROCEDURE 01: SP_TimKiemSach

DELIMITER $$

CREATE PROCEDURE SP_TimKiemSach (
    IN p_TuKhoa VARCHAR(255)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_TuKhoa VARCHAR(255);

    SET v_TuKhoa = TRIM(
        COALESCE(p_TuKhoa, '')
    );

    SELECT
        s.MaSach,
        s.TenSach,
        s.ISBN,
        s.NamXuatBan,
        s.NhaXuatBan,
        s.LanTaiBan,
        tl.TenTheLoai,

        (
            SELECT GROUP_CONCAT(
                tg.TenTacGia
                ORDER BY tg.TenTacGia
                SEPARATOR ', '
            )
            FROM SACH_TACGIA stg
            INNER JOIN TACGIA tg
                ON stg.MaTacGia = tg.MaTacGia
            WHERE stg.MaSach = s.MaSach
        ) AS DanhSachTacGia,

        (
            SELECT COUNT(*)
            FROM CUONSACH cs
            WHERE cs.MaSach = s.MaSach
        ) AS TongSoCuonSach,

        (
            SELECT COUNT(*)
            FROM VW_SachCoSan v
            WHERE v.MaSach = s.MaSach
        ) AS SoCuonCoSan

    FROM SACH s

    INNER JOIN THELOAI tl
        ON s.MaTheLoai = tl.MaTheLoai

    WHERE
        v_TuKhoa = ''

        OR LOCATE(v_TuKhoa, s.MaSach) > 0

        OR LOCATE(v_TuKhoa, s.TenSach) > 0

        OR LOCATE(v_TuKhoa, s.ISBN) > 0

        OR LOCATE(v_TuKhoa, s.NhaXuatBan) > 0

        OR LOCATE(v_TuKhoa, tl.TenTheLoai) > 0

        OR EXISTS (
            SELECT 1
            FROM SACH_TACGIA stg
            INNER JOIN TACGIA tg
                ON stg.MaTacGia = tg.MaTacGia
            WHERE stg.MaSach = s.MaSach
                AND LOCATE(
                    v_TuKhoa,
                    tg.TenTacGia
                ) > 0
        )

    ORDER BY s.TenSach, s.MaSach;

END$$

DELIMITER ;


CALL SP_TimKiemSach('Đắc Nhân Tâm');

CALL SP_TimKiemSach('MySQL');

CALL SP_TimKiemSach('Nguyễn Nhật Ánh');

CALL SP_TimKiemSach('Công nghệ thông tin');

CALL SP_TimKiemSach('');

CALL SP_TimKiemSach(NULL);

#Xây dựng SP_LichSuMuon
-- ==================================================
-- PROCEDURE 02: SP_LichSuMuon
-- Tra cuu lich su muon tra cua doc gia
-- ==================================================

DELIMITER $$

CREATE PROCEDURE SP_LichSuMuon (
    IN p_MaDocGia VARCHAR(10)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_TonTai INT DEFAULT 0;

    SET v_MaDocGia = UPPER(
        TRIM(COALESCE(p_MaDocGia, ''))
    );

    -- 1. Kiem tra ma doc gia
    IF v_MaDocGia = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'LS01: Ma doc gia khong duoc de trong';

    END IF;

    -- 2. Kiem tra doc gia ton tai
    SELECT COUNT(*)
    INTO v_TonTai
    FROM DOCGIA
    WHERE MaDocGia = v_MaDocGia;

    IF v_TonTai = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'LS02: Doc gia khong ton tai';

    END IF;

    -- 3. Tra cuu lich su muon
    SELECT
        dg.MaDocGia,
        dg.HoTen AS TenDocGia,

        pm.MaPhieu,
        ct.MaChiTiet,

        nv.MaNhanVien,
        nv.HoTen AS TenNhanVien,

        s.MaSach,
        s.TenSach,
        cs.MaCuonSach,

        pm.NgayMuon,
        pm.HanTra,
        ct.NgayTra,
        ct.TinhTrangLucTra,

        CASE

            WHEN ct.NgayTra IS NOT NULL
                AND ct.NgayTra > pm.HanTra
                THEN 'DaTraTre'

            WHEN ct.NgayTra IS NOT NULL
                THEN 'DaTra'

            WHEN CURDATE() > pm.HanTra
                THEN 'QuaHan'

            ELSE 'DangMuon'

        END AS TrangThaiMuon,

        FN_SoNgayQuaHan(
            pm.HanTra,
            ct.NgayTra
        ) AS SoNgayQuaHan

    FROM PHIEUMUON pm

    INNER JOIN DOCGIA dg
        ON pm.MaDocGia = dg.MaDocGia

    INNER JOIN NHANVIEN nv
        ON pm.MaNhanVien = nv.MaNhanVien

    INNER JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu

    INNER JOIN CUONSACH cs
        ON ct.MaCuonSach = cs.MaCuonSach

    INNER JOIN SACH s
        ON cs.MaSach = s.MaSach

    WHERE dg.MaDocGia = v_MaDocGia

    ORDER BY
        pm.NgayMuon DESC,
        pm.MaPhieu DESC,
        ct.MaChiTiet ASC;

END$$

DELIMITER ;

CALL SP_LichSuMuon('DG001');

CALL SP_LichSuMuon('DG002');

CALL SP_LichSuMuon('DG003');

CALL SP_LichSuMuon('DG004');

CALL SP_LichSuMuon('DG005');


#Xây dựng SP_TaoPhieuMuon
-- ==================================================
-- PROCEDURE 03: SP_TaoPhieuMuon
-- Tao phieu muon gom nhieu cuon sach
-- Su dung JSON, WHILE, TRANSACTION va EXIT HANDLER
-- ==================================================

DELIMITER $$

CREATE PROCEDURE SP_TaoPhieuMuon (
    IN p_MaPhieu VARCHAR(10),
    IN p_MaDocGia VARCHAR(10),
    IN p_MaNhanVien VARCHAR(10),
    IN p_NgayMuon DATE,
    IN p_HanTra DATE,
    IN p_DanhSachSach JSON
)
MODIFIES SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_SoLuongSach INT DEFAULT 0;
    DECLARE v_Index INT DEFAULT 0;

    DECLARE v_PhanTu JSON;
    DECLARE v_MaChiTiet VARCHAR(10);
    DECLARE v_MaCuonSach VARCHAR(10);

    DECLARE v_RawMaChiTiet LONGTEXT;
    DECLARE v_RawMaCuonSach LONGTEXT;

    DECLARE v_MaPhieu VARCHAR(10);
    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_MaNhanVien VARCHAR(10);

    -- ==============================================
    -- PHAN 1: KIEM TRA THAM SO DAU VAO
    -- ==============================================

    SET v_MaPhieu = UPPER(
        TRIM(COALESCE(p_MaPhieu, ''))
    );

    SET v_MaDocGia = UPPER(
        TRIM(COALESCE(p_MaDocGia, ''))
    );

    SET v_MaNhanVien = UPPER(
        TRIM(COALESCE(p_MaNhanVien, ''))
    );

    -- 1. Kiem tra cac ma dinh danh
    IF v_MaPhieu = ''
        OR v_MaDocGia = ''
        OR v_MaNhanVien = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM01: Thieu thong tin dinh danh phieu muon';

    END IF;

    -- 2. Kiem tra ngay muon va han tra
    IF p_NgayMuon IS NULL
        OR p_HanTra IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM02: Ngay muon va han tra la bat buoc';

    END IF;

    IF p_NgayMuon > CURDATE() THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM03: Ngay muon khong duoc o tuong lai';

    END IF;

    IF p_HanTra < p_NgayMuon THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM04: Han tra khong duoc truoc ngay muon';

    END IF;

    -- 3. Kiem tra danh sach JSON
    IF p_DanhSachSach IS NULL
        OR JSON_TYPE(p_DanhSachSach) <> 'ARRAY' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM05: Danh sach sach phai la mang JSON';

    END IF;

    SET v_SoLuongSach = JSON_LENGTH(
        p_DanhSachSach
    );

    IF v_SoLuongSach = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM06: Phieu muon phai co it nhat mot cuon sach';

    END IF;

    -- ==============================================
    -- PHAN 2: KIEM TRA CAU TRUC TUNG PHAN TU JSON
    -- ==============================================

    SET v_Index = 0;

    WHILE v_Index < v_SoLuongSach DO

        SET v_PhanTu = JSON_EXTRACT(
            p_DanhSachSach,
            CONCAT('$[', v_Index, ']')
        );

        IF JSON_TYPE(v_PhanTu) <> 'OBJECT' THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM07: Phan tu danh sach phai la JSON Object';

        END IF;

        -- Kiem tra su ton tai va kieu du lieu
        IF COALESCE(
            JSON_TYPE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaChiTiet'
                )
            ),
            ''
        ) <> 'STRING'

        OR COALESCE(
            JSON_TYPE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaCuonSach'
                )
            ),
            ''
        ) <> 'STRING' THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM08: MaChiTiet va MaCuonSach phai la chuoi';

        END IF;

        -- Lay gia tri truoc khi gan vao VARCHAR(10)
        SET v_RawMaChiTiet = TRIM(
            JSON_UNQUOTE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaChiTiet'
                )
            )
        );

        SET v_RawMaCuonSach = TRIM(
            JSON_UNQUOTE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaCuonSach'
                )
            )
        );

        -- Kiem tra do dai de tranh cat mat du lieu
        IF CHAR_LENGTH(v_RawMaChiTiet) = 0
            OR CHAR_LENGTH(v_RawMaChiTiet) > 10
            OR CHAR_LENGTH(v_RawMaCuonSach) = 0
            OR CHAR_LENGTH(v_RawMaCuonSach) > 10 THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM09: Ma chi tiet hoac ma cuon sach khong hop le';

        END IF;

        SET v_Index = v_Index + 1;

    END WHILE;

    -- ==============================================
    -- PHAN 3: THUC HIEN GIAO DICH LAP PHIEU MUON
    -- ==============================================

    BEGIN

        DECLARE v_DaBatDau BOOLEAN DEFAULT FALSE;

        DECLARE EXIT HANDLER FOR SQLEXCEPTION
        BEGIN

            IF v_DaBatDau THEN
                ROLLBACK;
            END IF;

            RESIGNAL;

        END;

        START TRANSACTION;

        SET v_DaBatDau = TRUE;

        -- 4. Kiem tra doc gia
        IF NOT EXISTS (
            SELECT 1
            FROM DOCGIA
            WHERE MaDocGia = v_MaDocGia
        ) THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM10: Doc gia khong ton tai';

        END IF;

        -- 5. Kiem tra nhan vien
        IF NOT EXISTS (
            SELECT 1
            FROM NHANVIEN
            WHERE MaNhanVien = v_MaNhanVien
        ) THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM11: Nhan vien khong ton tai';

        END IF;

        -- 6. Kiem tra trung ma phieu
        IF EXISTS (
            SELECT 1
            FROM PHIEUMUON
            WHERE MaPhieu = v_MaPhieu
        ) THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM12: Ma phieu muon da ton tai';

        END IF;

        -- 7. Them phieu muon
        INSERT INTO PHIEUMUON (
            MaPhieu,
            MaDocGia,
            MaNhanVien,
            NgayMuon,
            HanTra
        )
        VALUES (
            v_MaPhieu,
            v_MaDocGia,
            v_MaNhanVien,
            p_NgayMuon,
            p_HanTra
        );

        -- 8. Duyet danh sach sach
        SET v_Index = 0;

        WHILE v_Index < v_SoLuongSach DO

            SET v_PhanTu = JSON_EXTRACT(
                p_DanhSachSach,
                CONCAT('$[', v_Index, ']')
            );

            SET v_MaChiTiet = UPPER(
                TRIM(
                    JSON_UNQUOTE(
                        JSON_EXTRACT(
                            v_PhanTu,
                            '$.MaChiTiet'
                        )
                    )
                )
            );

            SET v_MaCuonSach = UPPER(
                TRIM(
                    JSON_UNQUOTE(
                        JSON_EXTRACT(
                            v_PhanTu,
                            '$.MaCuonSach'
                        )
                    )
                )
            );

            -- 9. Them chi tiet muon
            -- Trigger tu dong kiem tra dieu kien muon
            INSERT INTO CHITIETMUON (
                MaChiTiet,
                MaPhieu,
                MaCuonSach,
                NgayTra,
                TinhTrangLucTra
            )
            VALUES (
                v_MaChiTiet,
                v_MaPhieu,
                v_MaCuonSach,
                NULL,
                NULL
            );

            SET v_Index = v_Index + 1;

        END WHILE;

        -- 10. Xac nhan giao dich
        COMMIT;

        SET v_DaBatDau = FALSE;

    END;

    -- ==============================================
    -- PHAN 4: TRA VE KET QUA
    -- ==============================================

    SELECT
        v_MaPhieu AS MaPhieu,
        v_SoLuongSach AS SoCuonSach,
        'ThanhCong' AS KetQua;

END$$

DELIMITER ;



#Xây dựng SP_TraSach
-- ==================================================
-- PROCEDURE 04: SP_TraSach
-- Xu ly tra tung cuon sach
-- ==================================================

DELIMITER $$

CREATE PROCEDURE SP_TraSach (
    IN p_MaChiTiet VARCHAR(10),
    IN p_NgayTra DATE,
    IN p_TinhTrang VARCHAR(20)
)
MODIFIES SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_MaChiTiet VARCHAR(10);
    DECLARE v_TinhTrang VARCHAR(20);
    DECLARE v_SoDongCapNhat INT DEFAULT 0;

    SET v_MaChiTiet = UPPER(
        TRIM(COALESCE(p_MaChiTiet, ''))
    );

    SET v_TinhTrang = TRIM(
        COALESCE(p_TinhTrang, '')
    );

    -- 1. Kiem tra ma chi tiet
    IF v_MaChiTiet = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS01: Ma chi tiet muon khong duoc de trong';

    END IF;

    -- 2. Kiem tra ngay tra
    IF p_NgayTra IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS02: Ngay tra khong duoc de trong';

    END IF;

    IF p_NgayTra > CURDATE() THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS03: Ngay tra khong duoc o tuong lai';

    END IF;

    -- 3. Kiem tra tinh trang luc tra
    IF BINARY v_TinhTrang
        NOT IN ('Tot', 'HuHong') THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS04: Tinh trang luc tra khong hop le';

    END IF;

    -- 4. Cap nhat chi tiet dang muon
    -- Trigger kiem tra ngay tra va cap nhat CUONSACH
    UPDATE CHITIETMUON
    SET
        NgayTra = p_NgayTra,
        TinhTrangLucTra = v_TinhTrang
    WHERE MaChiTiet = v_MaChiTiet
        AND NgayTra IS NULL;

    SET v_SoDongCapNhat = ROW_COUNT();

    -- 5. Kiem tra ket qua cap nhat
    IF v_SoDongCapNhat = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS05: Luot muon khong ton tai hoac da tra';

    END IF;

    -- 6. Tra ve thong tin ket qua
    SELECT
        ct.MaChiTiet,
        ct.MaPhieu,
        ct.MaCuonSach,
        pm.NgayMuon,
        pm.HanTra,
        ct.NgayTra,
        ct.TinhTrangLucTra,
        cs.TinhTrangVatLy,

        FN_SoNgayQuaHan(
            pm.HanTra,
            ct.NgayTra
        ) AS SoNgayQuaHan,

        'ThanhCong' AS KetQua

    FROM CHITIETMUON ct

    INNER JOIN PHIEUMUON pm
        ON ct.MaPhieu = pm.MaPhieu

    INNER JOIN CUONSACH cs
        ON ct.MaCuonSach = cs.MaCuonSach

    WHERE ct.MaChiTiet = v_MaChiTiet;

END$$

DELIMITER ;








#Kiểm tra
SHOW PROCEDURE STATUS
WHERE Db = DATABASE();

SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'PROCEDURE'
ORDER BY ROUTINE_NAME;

SELECT
    SPECIFIC_NAME AS ProcedureName,
    ORDINAL_POSITION,
    PARAMETER_MODE,
    PARAMETER_NAME,
    DTD_IDENTIFIER
FROM INFORMATION_SCHEMA.PARAMETERS
WHERE SPECIFIC_SCHEMA = DATABASE()
    AND SPECIFIC_NAME IN (
        'SP_TimKiemSach',
        'SP_LichSuMuon',
        'SP_TaoPhieuMuon',
        'SP_TraSach'
    )
ORDER BY
    SPECIFIC_NAME,
    ORDINAL_POSITION;

SHOW CREATE PROCEDURE SP_TimKiemSach;

SHOW CREATE PROCEDURE SP_LichSuMuon;

SHOW CREATE PROCEDURE SP_TaoPhieuMuon;

SHOW CREATE PROCEDURE SP_TraSach;











#Kiểm thử SP_TimKiemSach
CALL SP_TimKiemSach('Đắc Nhân Tâm');

CALL SP_TimKiemSach('S005');

CALL SP_TimKiemSach('Nguyễn Nhật Ánh');

CALL SP_TimKiemSach('Công nghệ thông tin');

CALL SP_TimKiemSach('ZZZ_KHONG_TON_TAI');

CALL SP_TimKiemSach('');

CALL SP_TimKiemSach(NULL);

CALL SP_TimKiemSach('   MySQL   ');



CALL SP_TimKiemSach('%');

CALL SP_TimKiemSach('_');

CALL SP_TimKiemSach(
    ''' OR 1=1 --'
);



#Kiểm thử SP_LichSuMuon
CALL SP_LichSuMuon('DG001');

CALL SP_LichSuMuon('DG003');

CALL SP_LichSuMuon('DG005');

CALL SP_LichSuMuon('DG99999999');

CALL SP_LichSuMuon('');

CALL SP_LichSuMuon(NULL);


#Kiểm thử SP_TaoPhieuMuon
#Chuẩn bị dữ liệu đầu vào dùng chung
SET @NgayMuon = CURDATE();

SET @HanTra = DATE_ADD(
    CURDATE(),
    INTERVAL 14 DAY
);

SET @DanhSachHopLe = JSON_ARRAY(
    JSON_OBJECT(
        'MaChiTiet', 'CTT001',
        'MaCuonSach', 'CS002'
    )
);


#Kiểm thử tham số đầu vào
CALL SP_TaoPhieuMuon(
    '',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    NULL,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_SUB(CURDATE(), INTERVAL 1 DAY),
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_OBJECT(
        'MaChiTiet', 'CTT001',
        'MaCuonSach', 'CS002'
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    NULL
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY()
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY('CS002')
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 123,
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT1234567890123',
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG99999999',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV99999999',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PM001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

SELECT *
FROM PHIEUMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';


SELECT *
FROM PHIEUMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';


#Kiểm thử phối hợp với Trigger và tự động ROLLBACK
CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS001'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS003'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS99999999'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT001',
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT002',
            'MaCuonSach', 'CS002'
        )
    )
);


SELECT COUNT(*) AS SoPhieuMuon
FROM PHIEUMUON;

SELECT COUNT(*) AS SoChiTietMuon
FROM CHITIETMUON;

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT002',
            'MaCuonSach', 'CS004'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT003',
            'MaCuonSach', 'CS003'
        )
    )
);



SELECT
    (
        SELECT COUNT(*)
        FROM PHIEUMUON
        WHERE MaPhieu = 'PMT001'
    ) AS SoPhieuKiemThu,

    (
        SELECT COUNT(*)
        FROM CHITIETMUON
        WHERE MaPhieu = 'PMT001'
    ) AS SoChiTietKiemThu;



#Kiểm thử COMMIT thành công
CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);







#TC_SP_34 – Lập phiếu mượn nhiều cuốn sách
CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT002',
            'MaCuonSach', 'CS004'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT003',
            'MaCuonSach', 'CS006'
        )
    )
);



#Kiểm tra
SELECT
    pm.MaPhieu,
    pm.MaDocGia,
    pm.MaNhanVien,
    pm.NgayMuon,
    pm.HanTra,
    COUNT(ct.MaChiTiet) AS SoCuonSach
FROM PHIEUMUON pm
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE pm.MaPhieu = 'PMT001'
GROUP BY
    pm.MaPhieu,
    pm.MaDocGia,
    pm.MaNhanVien,
    pm.NgayMuon,
    pm.HanTra;

SELECT *
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach IN (
    'CS002',
    'CS004',
    'CS006'
);

CALL SP_LichSuMuon('DG001');



#Kiểm thử SP_TraSach
#Kiểm thử tham số không hợp lệ
CALL SP_TraSach(
    '',
    CURDATE(),
    'Tot'
);

CALL SP_TraSach(
    'CT005',
    NULL,
    'Tot'
);

CALL SP_TraSach(
    'CT005',
    DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    'Tot'
);

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    'Mat'
);

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    NULL
);

START TRANSACTION;

CALL SP_TraSach(
    'CT99999999',
    CURDATE(),
    'Tot'
);

ROLLBACK;

START TRANSACTION;

CALL SP_TraSach(
    'CT001',
    CURDATE(),
    'Tot'
);

ROLLBACK;

START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    '2026-11-19',
    'Tot'
);

ROLLBACK;


#Kiểm thử trả sách hợp lệ
#TC_SP_42 – Trả sách tình trạng tốt
START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    'Tot'
);

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachQuaHan
WHERE MaCuonSach = 'CS010';

ROLLBACK;

#TC_SP_43 – Trả sách tình trạng hư hỏng
START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    'HuHong'
);

SELECT
    ct.MaChiTiet,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.MaChiTiet = 'CT005';

ROLLBACK;

#TC_SP_44 – Trả sách quá hạn
START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    '2026-12-07',
    'Tot'
);

CALL SP_LichSuMuon('DG003');

ROLLBACK;

#7A.7.35. Kiểm thử trả từng cuốn trong phiếu mượn
#TC_SP_45 – Trả một phần phiếu mượn
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);

SELECT
    MaChiTiet,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001'
ORDER BY MaChiTiet;

ROLLBACK;

#TC_SP_46 – Trả toàn bộ phiếu trong một Transaction
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);

CALL SP_TraSach(
    'CTT002',
    CURDATE(),
    'Tot'
);

CALL SP_TraSach(
    'CTT003',
    CURDATE(),
    'HuHong'
);

kiểm tra:
SELECT
    COUNT(*) AS TongSoCuon,
    SUM(NgayTra IS NOT NULL) AS SoCuonDaTra,
    SUM(NgayTra IS NULL) AS SoCuonChuaTra
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

SELECT
    MaCuonSach,
    TinhTrangVatLy
FROM CUONSACH
WHERE MaCuonSach IN (
    'CS002',
    'CS004',
    'CS006'
);

ROLLBACK;

#TC_SP_47 – Một thao tác trả sách thất bại trong giao dịch nhiều sách
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);
#Thao tác đầu tiên thành công

CALL SP_TraSach(
    'CTT002',
    CURDATE(),
    'Mat'
);
#Thao tác thứ 2 phát sinh lỗi


ROLLBACK;

SELECT *
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

#7A.7.36. TC_SP_48 – Kiểm thử COMMIT trả sách
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);

COMMIT;

USE QuanLyThuVienMini_Test;

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS002';




#Kiểm thử xử lý giao dịch đồng thời
#Hai nhân viên đồng thời lập phiếu mượn
SELECT CONNECTION_ID();

USE QuanLyThuVienMini_Test;

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        )
    )
);




SELECT
    MaPhieu,
    MaDocGia,
    MaNhanVien
FROM PHIEUMUON
WHERE MaPhieu IN (
    'PMT001',
    'PMT002'
);

SELECT
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra
FROM CHITIETMUON
WHERE MaCuonSach = 'CS002'
    AND NgayTra IS NULL;

SELECT pm.MaPhieu
FROM PHIEUMUON pm
LEFT JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE pm.MaPhieu IN (
    'PMT001',
    'PMT002'
)
GROUP BY pm.MaPhieu
HAVING COUNT(ct.MaChiTiet) = 0;