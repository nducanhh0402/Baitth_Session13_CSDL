-- Phần A: Phân tích kiến trúc Trigger
-- Để giải quyết bài toán này, chúng ta cần xác định các yếu tố kỹ thuật then chốt sau:
-- Thời điểm kích hoạt (Timing): BEFORE INSERT.
-- Lý do: Chúng ta cần kiểm tra số dư và trạng thái ví trước khi dữ liệu được ghi vào bảng Service_Usages. Nếu ví bị khóa hoặc không đủ tiền, ta sẽ ngăn chặn (abort) hành động chèn ngay lập tức. Ngoài ra, việc dùng BEFORE cho phép chúng ta gán giá trị cho trường NEW.actual_price một cách trực tiếp.
-- Sự kiện (Event): INSERT trên bảng Service_Usages.
-- Biến cục bộ (Variables):
-- v_service_price: Lưu đơn giá lấy từ bảng Services.
-- v_wallet_balance: Lưu số dư hiện tại từ bảng Wallets.
-- v_wallet_status: Lưu trạng thái (Active/Inactive) của ví.
-- Phần B: Triển khai Code & Kiểm thử
-- 1. Triển khai Trigger AutoDeductWallet
DELIMITER //

CREATE TRIGGER AutoDeductWallet
BEFORE INSERT ON Service_Usages
FOR EACH ROW
BEGIN
    DECLARE v_service_price DECIMAL(18,2);
    DECLARE v_wallet_balance DECIMAL(18,2);
    DECLARE v_wallet_status VARCHAR(20);

    -- 1. Lấy thông tin giá dịch vụ
    SELECT price INTO v_service_price 
    FROM Services 
    WHERE service_id = NEW.service_id;

    -- 2. Lấy thông tin ví của bệnh nhân
    SELECT balance, status INTO v_wallet_balance, v_wallet_status
    FROM Wallets
    WHERE patient_id = NEW.patient_id;

    -- 3. Ràng buộc: Kiểm tra trạng thái ví
    IF v_wallet_status = 'Inactive' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Thất bại: Ví trả trước đang bị khóa';
    END IF;

    -- 4. Ràng buộc: Kiểm tra số dư
    IF v_wallet_balance < v_service_price THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Thất bại: Số dư ví không đủ để thanh toán';
    END IF;

    -- 5. Thực hiện: Gán giá thực tế vào bản ghi Service_Usages
    SET NEW.actual_price = v_service_price;

    -- 6. Thực hiện: Trừ tiền trong ví
    UPDATE Wallets 
    SET balance = balance - v_service_price
    WHERE patient_id = NEW.patient_id;

END //

DELIMITER ;

-- 2. Kịch bản kiểm thử (Test Cases)
-- Dưới đây là 3 kịch bản để nghiệm thu hệ thống:

-- Kịch bản 1: Giao dịch hợp lệ
-- Bệnh nhân 1 (Ví 500k, Active) đăng ký Siêu âm ổ bụng (200k)
-- Thực hiện đăng ký dịch vụ
INSERT INTO Service_Usages (patient_id, service_id) VALUES (1, 1);

-- Kiểm tra kết quả
SELECT * FROM Service_Usages WHERE patient_id = 1;
SELECT * FROM Wallets WHERE patient_id = 1; 
-- Kết quả mong đợi: actual_price = 200.000, balance còn 300.000.

-- Kịch bản 2: Thẻ bị khóa
-- Bệnh nhân 3 (Ví 1 triệu, nhưng trạng thái Inactive).
-- Thực hiện đăng ký dịch vụ (Dự kiến lỗi)
INSERT INTO Service_Usages (patient_id, service_id) VALUES (3, 2);

-- Kết quả: 
-- Error: Thất bại: Ví trả trước đang bị khóa

-- Kịch bản 3: "Cháy" ví (Không đủ tiền)
-- Bệnh nhân 2 (Ví còn 50k) đăng ký Chụp X-Quang (250k).
-- Thực hiện đăng ký dịch vụ (Dự kiến lỗi)
INSERT INTO Service_Usages (patient_id, service_id) VALUES (2, 3);

-- Kết quả: 
-- Error: Thất bại: Số dư ví không đủ để thanh toán