# PetServe Z · Lộ trình trợ lý cá nhân

[Trợ lý dự án · Đợt 1 · Z Desk 0.13.0](owner/TRO-LY-DU-AN.md) · Mỗi trợ lý là một dự án Antigravity có skill và bộ nhớ riêng. Giao việc, xem tệp đã đổi, hoàn tác, xin quyền chạy lệnh ngay trong Văn phòng AI. Bài thử nhỏ với Antigravity thật trên PC đạt 9 mục. PR nháp, chờ thử cả luồng trên PC và duyệt.

[Sửa các chức năng sẵn có cho chạy ổn định · 2.57.0+4101, Z Desk 0.12.0](owner/Z-ON-DINH.md) · Lời nhắc đúng ngày, không tạo giờ đã qua, xem việc mai và tuần sau, bật tắt xóa báo thức bằng câu chat, nhạc và Telegram tự nối lại. PR nháp, chờ thử điện thoại, PC và duyệt.

[Z hỏi lại khi chưa hiểu câu · 2.56.0+4100, Z Desk 0.11.0](owner/Z-HOI-LAI.md) · Câu lạ thì AI đọc giúp, Z hiện thẻ “Mình hiểu là…” và chờ bấm Làm. Thiếu thông tin thì hỏi một câu kèm nút. Làm xong thì nhớ cách nói, lần sau không cần AI. Dán link YouTube trơn là PC tải nhạc. PR nháp, chưa thử với AI thật, chờ thử điện thoại, PC và duyệt.

[Hẹn giờ và nhắc việc bằng câu nói thường ngày · 2.55.0+4099](owner/CAU-NOI-THUONG-NGAY.md) · Z hiểu “tạo bộ đếm ngược 15p liên tục 8 lượt” và “lên lịch nhắc… vào 23 hàng ngày”. AI không còn được báo đã làm việc mà máy chưa làm. PR nháp, chờ thử điện thoại và duyệt.

[Bộ nhớ chung điện thoại và PC · Đợt 2 · 2.54.0+4098, Z Desk 0.10.0](owner/BO-NHO-CHUNG-2.md) · Z tự lưu điều đáng nhớ khi trò chuyện, báo một dòng kèm Hoàn tác. Chuyện đang nói ở máy này nói tiếp được ở máy kia. Z Desk có thêm trang Trò chuyện. PR nháp, chưa thử với AI thật, chờ thử điện thoại, PC và duyệt.

[Android 2 · Chia việc ba ngả · 2.53.0+4097, Z Desk 0.9.0](owner/BA-NGA.md) · Việc Z tự làm được thì làm tại máy, câu cần AI hỏi AI trên PC, PC tắt thì hỏi AI trên điện thoại. Mỗi câu trả lời ghi rõ ngả. PR nháp, chưa thử với khóa thật, chờ thử điện thoại, PC và duyệt.

[Z Desk 1 · Mở khóa AI trên PC · Z Desk 0.8.0](../desktop/TRO-LY.md#mở-khóa-ai-trên-pc) · Thêm bài kiểm tra CLI trong Việc → Kết nối, đạt thì trợ lý soạn được và dùng chung Điều Z nhớ. Sửa cách đọc tên mô hình và tham số Antigravity theo tài liệu mới. PR nháp, chưa chạy với CLI thật, chờ thử trên Windows và duyệt.

[Bộ nhớ chung điện thoại và PC · Đợt 1 · 2.52.0+4096](owner/BO-NHO-CHUNG.md) · Hai máy cùng giữ danh sách Điều Z nhớ, khớp qua Drive và Tailscale. Nhớ, hỏi, quên không cần AI. PR nháp, chờ thử đường Drive, thử máy và duyệt. AI dùng danh sách này từ các đợt sau.

[Z Desk · Nhóm Telegram cho từng dự án](../desktop/VAN-PHONG.md#nhóm-telegram) · Đã viết TG1–TG3 trên nhánh riêng. Ghép qua tài khoản chủ máy và xác nhận trên PC. Phân công cục bộ theo nội dung, không tự gọi AI. Đã thử bot giả trên Linux, chờ Windows và Telegram thật.

[Z Desk · Khung văn phòng đa dự án](../desktop/VAN-PHONG.md) · Đã gộp vào main giao diện PC, thư viện kỹ năng và sổ cục bộ tách nội dung theo dự án. Đã kiểm tra trên Linux với dữ liệu giả. Chờ thử trên Windows và Owner nghiệm thu.

[Ra lệnh bằng giọng nói · V1 và V2](owner/VOICE-COMMANDS.md) · Giữ Z → Ra lệnh để nói trực tiếp. Giữ Z → Nói để soạn tin. Bật Hội thoại trong Cài đặt → Menu giữ Z. Đã ghép V1 và V2 vào main ở [8d77e3e](https://github.com/trungtn87/Ai-PetServe/commit/8d77e3e977e957247018a92a5289646cdc738e0a).

[V3 “Z ơi”](owner/VOICE-WAKE.md) · Đã ghép vào main trên 2.42.0+4084. Mặc định tắt. Mở Cài đặt → Z nổi → Gọi “Z ơi” để học ba mẫu và bật một phiên cả khi dùng app khác. Chờ thử nhận giọng, độ trễ và pin trên điện thoại thật.

[V4 · Nói liền, ngắt lời và dời việc](owner/VOICE-V4.md) · Đã ghép vào main từ nền V3 [749e293](https://github.com/trungtn87/Ai-PetServe/commit/749e2936c60dbae2eef18945a4c8b933dc16a14e). Giữ phiên bản hiện tại của main 2.43.0+4085. Nói liền cần Android 13 trở lên. Ngắt lời cần học mẫu. Cả hai đều tắt đầu phiên. Chờ thử Google, tiếng vọng và pin trên điện thoại, sau đó Owner nghiệm thu.

[Android 1 · Giọng nói chạy chắc · 2.51.0+4093](owner/VOICE-V4.md) · “Z ơi” đổi sang bộ nhận giọng dự phòng khi lỗi, hiểu cách nói thường ngày, thẻ đang chờ không chặn lệnh khác, hiện câu Z đã nghe. PR nháp, chờ thử điện thoại và duyệt.

[Bộ nhớ của Z · Đợt 04](owner/BO-NHO-THONG-NHAT-04.md) · [Kế hoạch 1.3](owner/KE-HOACH-1.3.md) tích hợp cùng V4, Z Desk 0.6 và lịch sử bước chân trên Sheets của 2.43.0+4085. Z lưu tại máy, tự gửi các thay đổi lên Drive khi đang dùng app. Ghi chú riêng chỉ gửi bản mã khi bật. Có thể xem và chép từng nhóm, giữ bản game khi xung đột và bổ sung đường GPS còn thiếu. Đã thử với dữ liệu giả, chờ build APK, thử thiết bị và Owner nghiệm thu. Dừng trước 05.

[Xử lý trên máy · Đợt 02, kế hoạch 1.2](owner/XU-LY-TAI-MAY-02.md) · Z nhận lệnh tại máy trong app và Z nổi. Không tự gọi AI trong chat, sức khỏe, MoneyFlow, báo thức, cấu hình và Z Desk. Giữ các nút giao báo cáo có xác nhận của Z Desk 0.6. Dừng tác nhân AI nhiều bước. Giữ khóa, lịch sử và các thao tác trực tiếp. Đã viết trên nền Đợt 01 và thử bằng dữ liệu giả. Chờ thử Android, Windows và Owner nghiệm thu. Hoãn Đợt 03 vì ít dùng dịch và rút gọn.

[Ổn định dữ liệu · Đợt 01, kế hoạch 1.2](owner/ON-DINH-DU-LIEU-01.md) · T1–T3 trên nền 2.42.0+4084. Bảo toàn tệp chat và hàng chờ, giữ nháp đến khi lưu, hẹn lại MoneyFlow khi Drive trả 429. Đã viết và kiểm tra bằng dữ liệu giả. Chờ kiểm tra APK, thử điện thoại và Owner nghiệm thu.

[Sức khỏe trên Drive · 2.42.0+4084](owner/SUC-KHOE.md#trên-drive) · Xem 12 tháng trên máy, tự lưu số và đường đi khi đăng nhập Google, chép lại phần thiếu khi đổi máy. Đã viết, chờ Owner thử máy.

[Sức khỏe · Giờ ngủ đoán quá dài · 2.51.2+4095](owner/SUC-KHOE.md#giờ-ngủ-2140) · Giấc máy đoán quá 14 giờ không còn làm sai trung bình, Chat và bảng Drive, vẫn hiện để sửa. PR nháp, chờ thử điện thoại và duyệt.

[Z đếm bước trên Android 13 trở xuống · 2.43.0+4085](owner/SUC-KHOE.md#bước-chân) · Lịch sử bước chỉ lưu ở Google Sheets. Chưa đăng nhập hoặc mất mạng thì xem được số gần đây mà điện thoại cung cấp. Chờ đối chiếu với số bước đếm tay trên máy thật.

[Z def · Súng quay theo đạn · 2.50.0+4092](owner/Z-DEF.md#súng-quay-theo-đạn) · Tháp có nòng quay đầu súng về phía quái đang bắn, đạn bay ra từ đầu nòng. PR nháp, chờ thử điện thoại và duyệt.

[Z def · Ngoài trận cũng sống · 2.49.0+4091](owner/Z-DEF.md#ngoài-trận-cũng-sống) · Căn cứ có robot, đèn, khói và tháp gác. Nút lún, nâng tháp có khoảnh khắc. Chuẩn bị gọn một màn. Mệnh lệnh và Quái tiến hóa sang kiểu thép. Bản cuối của đợt nâng cấp. [#144](https://github.com/trungtn87/Ai-PetServe/pull/144) đã vào main ngày 30/12. Chờ thử điện thoại.

[Z def · Mỗi khu một chiến trường · 2.48.0+4090](owner/Z-DEF.md#mỗi-khu-một-chiến-trường) · Năm khu có boong và máy móc riêng thay khối thép. Tháp quay và nghiêng về mục tiêu, quái nghiêng khi rẽ và ngã xuống khi chết. [#142](https://github.com/trungtn87/Ai-PetServe/pull/142) đã vào main ngày 30/12. Chờ thử điện thoại.

[Z def · Trùm ra trùm · 2.47.0+4089](owner/Z-DEF.md#trùm-ra-trùm) · Trùm to gấp rưỡi, nứt dần theo ba hồi, phá cửa vào sân và nổ dây chuyền lúc gục. Đòn lớn dùng lửa, sét, axit. Vùng trúng đòn giữ nguyên. [#141](https://github.com/trungtn87/Ai-PetServe/pull/141) đã vào main ngày 29/12. Chờ thử điện thoại.

[Z def · Mượt và có lực · 2.46.0+4088](owner/Z-DEF.md#mượt-và-có-lực) · Quái và đạn đi mượt theo màn hình. Lửa, khói, sét, băng mới cho cả ba chế độ. Gộp số sát thương, dọn chữ khỏi sân, có đồng hồ khung hình. [#140](https://github.com/trungtn87/Ai-PetServe/pull/140) đã vào main ngày 29/12. Chờ thử điện thoại.

[Z def · Sửa giao diện và dáng quái · 2.45.0+4087](owner/Z-DEF.md#sửa-giao-diện-và-dáng-quái) · Quái, trùm, đầu đàn và máy có dáng đi, dáng đánh thật. Sửa bộ lọc Cây tiến hóa, Mắt chúa lúc giận, chữ trên cổng và mũi tên kéo ghép. [#139](https://github.com/trungtn87/Ai-PetServe/pull/139) đã vào main ngày 29/12. Chờ thử điện thoại.

[Z def · Bài có việc khác · 2.44.0+4086](owner/Z-DEF.md#bài-có-việc-khác) · Bài 2 và 4 từ Chương 6 có hộ tống xe, giữ máy khoan, phá ổ hoặc chặn kẻ trộm. Từ lần thua thứ năm, màn kết quả nhắc cách về giữ tường. [#134](https://github.com/trungtn87/Ai-PetServe/pull/134) đã vào main ngày 29/12. Chờ thử điện thoại.

[Z def · Làm mới giao diện · 2.41.0+4082](owner/Z-DEF.md#làm-mới-giao-diện) · Căn cứ gọn trên máy nhỏ, tranh quái và tháp mới, bộ lọc nâng cấp, cảnh báo trùm, so sánh bản lưu. Giữ nguyên luật chơi và bản lưu v10. Chờ thử điện thoại và Owner duyệt.

[Hỏi Z về sức khỏe trong Chat · 2.40.0+4081](owner/SUC-KHOE.md#hỏi-z-trong-chat) · [PR #126](https://github.com/trungtn87/Ai-PetServe/pull/126). Hỏi trực tiếp bằng chữ hoặc giọng. Ở bản 2.40, điện thoại tính số tổng và trung bình cho Gemini, Claude dự phòng theo C1. Từ Đợt 02, Z hiển thị số tại máy và dừng cả hai đường gọi. Tin riêng chỉ lưu trên máy. Chờ Owner thử trong app và Z nổi.

[Đếm ngược và chuông nhắc việc · 2.39.0+4080](z_alarm.md#đếm-ngược) · Đặt một hoặc nhiều lượt, nghỉ giữa lượt, bật chuông riêng từng việc. Chờ thử máy.

[Trợ lý ngoại tuyến · Ghép bốn nhóm](owner/parallel/integration.md) · Đã ghép trên nền 2.38.0+4079. Chat nhận lệnh trên máy, Hôm nay mở từ Tổng quan và Việc, Trí nhớ đọc chữ từ ảnh, Phân tích chỉ đọc dữ liệu khi yêu cầu. Chờ thử trên điện thoại.

[Báo thức · Nhiệm vụ tiếng Anh theo lịch](z_alarm.md#chọn-nhiệm-vụ-cho-từng-lịch) · Đã thêm công tắc và 1.000 từ mới. Đã kiểm thử Flutter với lịch cũ, tắt một chạm và chuyển phiên. Chờ thử trên điện thoại.

[Z def · Cấp chỉ huy · 2.38.0+4079](owner/Z-DEF.md#cấp-chỉ-huy) · Nhận kinh nghiệm khi chốt ván, chọn học thuyết và sơn tháp. Gộp cả bốn phần trong PR nháp #132, chờ thử máy và duyệt.

[Z def · Trùm ba hồi · 2.37.0+4078](owner/Z-DEF.md#trùm-ba-hồi) · Chặn đòn trong 7 giây, gặp Cỗ máy điên ở Nhà máy từ Chương 12. Trong PR nháp #132, chờ thử máy và duyệt.

[Z def · Lái máy mới và Săn trùm · 2.35.0+4076](owner/Z-DEF.md#lái-máy-mới-và-săn-trùm) · Đồ trên đường, cửa nạp, trùm hai hồi và mười bậc Săn trùm. Đã đo bốn máy, chưa thử điện thoại, chờ Owner duyệt.

[Z def · Rương sao và điểm khu · 2.36.0+4077](owner/Z-DEF.md#rương-sao-và-điểm-khu-đang-chơi) · Hai mốc thưởng từ Chương 4, mục lục và điểm ván Sinh tồn chưa chốt. Thưởng dưới 10%. Người máy giỏi có thể học công thức sớm hơn nhờ lõi khu. Chưa thử điện thoại, chờ Owner duyệt.

[Z def · Máy của khu · 2.34.0+4075](owner/Z-DEF.md#máy-của-khu) · Từ Chương 6, chờ quái vào vùng rồi chạm nút máy dưới sân. Trữ ba lượt qua các đợt và Đánh tiếp. Giữ bản lưu v10, Sinh tồn và Lái máy. Chờ thử điện thoại và duyệt merge.

[Z def · Menu giữ Z · 2.31.0+4072](owner/Z-DEF.md#menu-giữ-z) · Từ ứng dụng khác, giữ Z rồi chạm **Z def** để vào game hoặc trở lại đúng trận. Bật sẵn, có thể tắt trong Cài đặt. Chờ thử điện thoại và duyệt merge.

[Z def · Sinh tồn · Bản đồ khu · 2.30.0+4071](owner/Z-DEF.md#sinh-tồn--bản-đồ-khu) · PR a đã vào main qua #122. PR b thay sảnh thẻ bằng bản đồ, mở vùng mới qua khu trùm, xếp hạng, lưu ván và chốt ván cũ một lần. Đã đo 720 khu và so Máy đánh giúp trên 20 bài. Chờ chơi thử trên điện thoại và duyệt merge.

[Z def · 2.28.0+4069](owner/Z-DEF.md#ghép-tự-do-và-hai-đợt-mới) · Từ Chương 4, kéo hai tháp cấp trận 3 để ghép, xây lại ô vừa trống và đánh thêm hai đợt trước đợt cuối. [PR #121](https://github.com/trungtn87/Ai-PetServe/pull/121) đã merge. 12/12 công thức hiếm đạt. Còn 16/169 cặp thường ngoài mốc, chưa thử máy.

[Z def · 2.26.0+4067](owner/Z-DEF.md#module-mở-ở-cấp-3) · Tháp tự gắn module ở cấp trận 3, đổi ngay trên sân. PR nháp #119 đạt mốc bot với thưởng nghiên cứu 60% từ khi xây, không bài kẹt tới Chương 120. Chưa thử máy, chưa duyệt merge.

[Z def · 1A · 2.25.0+4066](owner/Z-DEF.md#mỗi-khu-một-bầy-quái) · Mỗi khu có hai quái riêng từ Chương 6 mở mới. Xem cách trị ở trinh sát và Sổ quan sát. [Bản lưu gọn](owner/Z-DEF.md#bản-lưu-gọn) giữ lịch cũ. Chờ Owner duyệt merge và thử máy.

[Z def · Giai đoạn 20B · 2.24.0+4065](owner/Z-DEF.md#lắp-lõi-vào-tháp) · Mỗi tháp lắp được một lõi trùm, bốn loại bốn kiểu đánh, ba cấp. Tháo ra lấy lại đủ lõi. Tháp có lõi có vòng sáng và huy hiệu trong trận. Bản lưu chuyển sang kiểu 9, giữ lại bản trước cập nhật. Đã kiểm tra trên Linux, chờ Owner duyệt merge và thử máy.

[Z def · Giai đoạn 20A · 2.23.0+4064](owner/Z-DEF.md#đánh-tiếp-và-gọi-máy) · Từ Chương 2, thắng xong được đánh tiếp tối đa năm đợt thêm để lấy thêm tới 300% thưởng, vỡ tường thì mất hai phần ba phần thêm. Trong đợt thêm gọi được máy của Lái máy ra giữ tường. Sao và thưởng của bài chốt từ lúc thắng. Đã kiểm tra trên Linux, chờ Owner duyệt merge và thử máy.

[Z def · Giai đoạn 19B · 2.22.0+4063](owner/Z-DEF.md#bộ-thẻ-và-ngã-rẽ) · Sinh tồn: vào thẳng tới ba phần tư kỷ lục, bốn bộ thẻ có sức riêng, thêm bốn thẻ, ngã rẽ sau mỗi trùm, mốc kỷ lục nhận lõi trùm. Đã kiểm tra trên Linux, đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 19A · 2.21.0+4062](owner/Z-DEF.md#món-ghép-và-chạy-tiếp) · Lái máy: năm món ghép từ mười món ở cổng, hạ trùm xong chạy tiếp tầng sau với đồ đang mang, chuỗi được lưu. Đã kiểm tra trên Linux, đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 18B · 2.20.0+4061](owner/Z-DEF.md#ghép-tháp-bằng-lõi) · Ghép tháp mở từ Chương 12, mỗi cách tốn 3 lõi trùm và 1500 linh kiện, không tốn ngọc nữa. Thêm Mắt sấm, Bãi mìn lửa, Bầy chó độc cho ba tháp mới. Cách ghép đã học giữ nguyên. Đã kiểm tra trên Linux, đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 18A · 2.19.0+4060](owner/Z-DEF.md#bốn-máy-mỗi-tầng-một-luật) · Thắng trùm lần đầu nhận 1 lõi. Lõi mở Máy tia, Máy cối, Máy lửa cho Lái máy, mỗi máy bắn một kiểu. Từ Tầng 3 mỗi tầng có một luật riêng, gara ghi trước. Chiến dịch và Sinh tồn giữ nguyên luật. Đã kiểm tra trên Linux, đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 17B · 2.18.0+4059](owner/Z-DEF.md#đợt-cuối-có-chuyện) · Từ Chương 4, giữa đợt cuối của bài 1–4 có quái đầu đàn to gấp đôi, có tên và thanh máu riêng. Tháp nâng kịch lên được Siêu tháp, 250 năng lượng, mạnh gấp 2,5 lần tới hết trận, mỗi trận một lần. Lái máy và Sinh tồn giữ nguyên luật. Đã kiểm tra trên Linux, đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 17A · 2.17.0+4058](owner/Z-DEF.md#trùm-theo-khu-và-ba-tháp) · Từ Chương 4, bài 5 gặp trùm của khu: Mắt chúa, Khổng lồ độc, Chó ba đầu hoặc Nữ chúa. Hạ trùm bài 20, 30, 40 mở Tháp mắt thần, Máy thả bình độc, Chuồng chó máy. Chương đã mở giữ Nữ chúa, Chương 1–3 giữ nguyên. Đã kiểm tra trên Linux, đã merge, chờ Owner thử máy.

[Z def · Sửa lỗi lúc thắng trận · 2.16.1+4057](owner/Z-DEF.md#sửa-lỗi-2161) · Vừa thắng một bài chiến dịch từ Chương 2, màn trận bị lỗi vẽ gần một giây trước màn kết quả. Đã sửa và có test. Đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 16B · 2.16.0+4056](owner/Z-DEF.md#quà-chờ) · Căn cứ có kho linh kiện đầy sau 8 giờ, ba việc hôm nay kèm hộp quà và 24 huy hiệu. Máy chỉ huy đánh lại bài chiến dịch đã thắng để kiếm linh kiện, không tính sao. Không chạy ngầm, không thông báo. Chiến dịch giữ nguyên luật. Đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 16A · 2.15.0+4055](owner/Z-DEF.md#ba-trùm-mới) · Ba trùm mới cho Sinh tồn và Lái máy: Mắt chúa, Khổng lồ độc, Chó ba đầu, có màn ra mắt kèm điểm yếu. Quái nổ theo màu tháp, đếm hạ liền, con cuối chậm lại một nhịp, rung nhẹ. Sổ quan sát ghi trùm đã hạ. Chiến dịch giữ nguyên. Đã merge, chờ Owner thử máy.

[Sức khỏe · Giờ ngủ · 2.14.0+4054](owner/SUC-KHOE.md#giờ-ngủ-2140) · Màn Sức khỏe có thêm giờ ngủ và giờ dậy do điện thoại đoán, xem 30 đêm, sửa hoặc thêm được từng đêm. Mặc định tắt, dữ liệu chỉ nằm trên máy. Đã kiểm tra tự động bằng dịch vụ giả, chưa biết độ chính xác thật. Chờ Owner thử 3 đêm.

[Z def · Giai đoạn 15B · 2.13.0+4053](owner/Z-DEF.md#sinh-tồn) · Chế độ mới Sinh tồn: máy chỉ huy tự xây và tự đánh, hết mỗi đợt chọn một trong ba thẻ, có 18 thẻ. Năm đợt một khu và một Nữ chúa, trụ tới khi vỡ tường, lưu kỷ lục, đóng app rồi chơi tiếp được. Ván thường 5 đến 6 phút ở ×2. Chiến dịch giữ nguyên. Đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 15A · 2.11.0+4051](owner/Z-DEF.md#lái-máy) · Chế độ mới Lái máy: một ngón tay kéo máy sang trái, sang phải, máy tự bắn, ván hơn 2 phút, trùm cuối ván, tầng và cấp máy không giới hạn. Linh kiện dùng chung với chiến dịch, ba ván đầu trong ngày thưởng đủ. Chiến dịch giữ nguyên luật và cân bằng. Đã merge, chờ Owner thử máy.

[Z def · Giai đoạn 14 · 2.10.0+4050](owner/Z-DEF.md#căn-cứ-và-các-màn-mới) · Căn cứ 3D có năm công trình lớn dần theo cấp nâng, đường chiến dịch theo chương, chọn đội bằng hình, cây tiến hóa gọn trong một màn, màn kết quả có sao rơi. Dấu Màng nhầy không còn che quái. Luật, cân bằng, bản lưu và phát lại giữ nguyên. Không làm âm thanh theo lời Owner. Đã merge, có bản cài, chờ Owner thử máy.

[Z def · Giai đoạn 13 · 2.9.0+4049](owner/Z-DEF.md#bản-đồ-nhiều-đường) · Từ Chương 6, bài 1–4 có bản đồ tự sinh riêng với 1–4 đường, mười kiểu đi. Hai ô tháp nằm giữa bàn cạnh khúc cua, tháp ưu tiên quái còn ít đường nhất. Thua 5 lượt một bài thì được bỏ một luật khó hoặc đổi bản đồ. Ổ trứng tự vỡ sau 6 lứa. Bài trùm và chương đã mở giữ bản đồ cũ. Đã kiểm tra trên Linux, chờ Owner thử máy.

[Z def · Giai đoạn 12B · 2.8.0+4048](owner/Z-DEF.md#hình-ảnh-12b) · Mười tháp đổi hình ở cấp 4, 7, 10 và chín tháp ghép có hình riêng. Năm khu theo chương, động tác riêng khi đập tường, hồi máu, đào đất, nở và gọi bầy, thời tiết vẽ mới. Mỗi trận chỉ nạp tranh cần dùng. Luật, cân bằng, bản lưu và phát lại giữ nguyên. Các màn ngoài trận làm ở giai đoạn 14. Đã merge, có bản cài, chờ Owner thử máy.

[Z def · Giai đoạn 12A · 2.7.0+4047](owner/Z-DEF.md#hình-ảnh-12a) · Trận đánh dùng tranh 3D có chuyển động: 13 quái đột biến, trùm, 10 tháp máy, sàn thép và mười loại đạn riêng. Thanh trên, thẻ tháp, nút kỹ năng và màn kết quả làm mới. Đổi tên gọi cả game. Luật, cân bằng, bản lưu và phát lại giữ nguyên, bảng bot giống hệt 4046. Đã kiểm tra trên Linux, chờ Owner thử máy.

[Z def · Giai đoạn 11 · 2.6.0+4046](owner/Z-DEF.md#bản-đồ-theo-chương) · Từ Chương 6, mỗi chương có một bản đồ: Hai cổng, Phễu đá, Ba cổng nhỏ, Hào nước, Đường rẽ hoặc Tường thẳng. Rào chia cổng, vỡ một cổng là thua. Bài cũ giữ nguyên. [Đo 245 bài](owner/Z-DEF.md#giai-đoạn-11--4046) đạt 156 lần thắng đầu của bot thường, 120 lần 3 sao đầu của đội cố định và 237 lần 3 sao trong ba lượt của bot giỏi. Đã kiểm tra trên Linux, chờ Owner thử máy.

[Trang chủ gọn · 2.5.1+4045](owner/V1.4.md#trang-chủ-gọn--2514045) · Trang chủ còn 8 ô. Giữ ô Chat để nói, Chuyển tệp nằm trong Máy tính, Lịch sử chat nằm trong Cài đặt. Chờ Owner thử máy.

[Sức khỏe · Đạp xe có bản đồ và bước chân · 2.5.0+4044](owner/SUC-KHOE.md) · Z ghi chuyến đạp bằng GPS, vẽ đường đi trên OpenStreetMap và đọc bước chân từ Health Connect. Dữ liệu chỉ nằm trên máy. Đã kiểm tra tự động bằng GPS, Health Connect và ảnh bản đồ giả. Chờ Owner thử máy.

[Z def · Giai đoạn 10 · 2.4.0+4043](owner/Z-DEF.md) · Chương 12 trở đi có thời tiết. Thêm Độc, ba tháp, ba cách ghép và bốn loài bọ. Bản lưu 4042 giữ nguyên lịch đã tạo. [Đo 245 bài](owner/Z-DEF.md#giai-đoạn-10--4043) đạt 157 lần thắng đầu của bot thường, 118 lần 3 sao đầu của đội cố định và 238 lần 3 sao trong ba lượt của bot giỏi. Mỗi tháp mới được đặt ít nhất 15,3% sau khi mở. Đã kiểm tra trên Linux, chờ Owner thử máy.

[Z def · Giai đoạn 9b · 2.3.0+4042](owner/Z-DEF.md#sao-thứ-ba) · Từ Chương 4, thắng và giữ 60% máu rào để được 2 sao, hoàn thành thử thách để đạt 3 sao. Giữ kỷ lục cũ. [Đo Chương 12–60](owner/Z-DEF.md#bảng-bot) được 157/245 lần thắng đầu của bot thường, 122/245 lần 3 sao đầu với bộ Mọc rễ và 238/245 lần 3 sao trong 3 lượt của bot giỏi. Đối chứng dùng k=2 ở lượt đầu, có lượt gỡ k=3 sau khi thua. Chờ thử trên thiết bị.

[Z def · Giai đoạn 9 · 2.2.0+4041](owner/Z-DEF.md) · Cây tiến hóa theo tab và đường bắn rõ hơn. Bọ sợ và chịu được từng nguyên tố, thích nghi theo 5 chiến thắng. Ngọc và thông thạo từ Chương 12, ghép nguyên tố từ Chương 22. Phần A trùng 518 dòng với c0b66f4. Phần B đo 245 bài từ Chương 12 đến 60, bot thường thắng ngay 64,90%, bot giỏi cùng bộ tháp xoay đạt 3 sao ngay 58,78%. Đã kiểm tra trên Linux và Drive giả. Chờ Owner thử thiết bị.

[Z def · Giai đoạn 8 · 2.1.0+4040](owner/Z-DEF.md) · Bảy tháp nguyên tố bảo vệ rào đá trước đàn bọ. Nguyên tố chỉ dùng để nhận diện. Giữ luật, cân bằng, lịch bài và bản lưu. Đã đối chiếu bot, phát lại, bản 4039, ảnh chuẩn và Drive giả trên Linux. Chờ Owner thử trên thiết bị. Giai đoạn 9 mới xét tương tác nguyên tố, giai đoạn 10 mới thêm tháp, bọ và thời tiết.

[Z def · Giai đoạn 7 · 2.0.0+4039](owner/Z-DEF.md) · Cây tiến hóa gom nâng cấp, chọn hướng đỉnh và tinh luyện tháp, Tường. Trinh sát báo giới hạn tháp ở bài tạo mới. Giữ bài đã lưu, đồ đã mua và tháp đã mở. Đã đo bot tới Chương 60, kiểm ảnh chuẩn, lưu máy và Drive giả trên Linux. Chờ Owner thử trên điện thoại.

[Z def · Giai đoạn 6 · 1.9.0+4038](owner/Z-DEF.md) · Nâng tháp bằng điện khi đã xây kín tường. Mở Cuộn sét, Súng cối và khe thứ năm. Trinh sát báo robot chuyên dụng và phối hợp tháp. Giữ lịch robot đã lưu trên máy và Drive. Đã kiểm tra 50 bài, 220 đợt, ảnh chuẩn, lưu máy và Drive giả. Chờ Owner thử điện thoại.

[Z def · Giai đoạn 5 · 1.8.0+4037](owner/Z-DEF.md) · MOTHER-01 ở bài 5, chọn mệnh lệnh sau đợt 2, giải mã sáu công nghệ và giảm bước tăng máu từ Chương 12. Đã đo bot Chương 1–21, kiểm chuyển bản lưu, Drive giả và ảnh chuẩn. Chờ Owner thử điện thoại.

[Z def · Giai đoạn 4 · 1.7.0+4036](owner/Z-DEF.md) · Chương vô tận từ bài 5, tiến hóa theo chương, lưu trên máy và sao lưu Drive. Đã kiểm tra 50 bài, 220 đợt, ảnh chuẩn và Drive giả. Chờ Owner thử điện thoại.

[Z def · Giai đoạn 3 · 1.6.0+4035](owner/Z-DEF.md) · Robot tiến hóa theo 3 trận gần nhất trên máy. Đã kiểm tra chuyển bản lưu, trinh sát, Kho dữ liệu, ảnh chuẩn và bot cả ba giai đoạn. Bot kém đổi đồ qua từng bài trong tối đa 2 lượt. Sau hai lần tiến hóa, đổi đồ hơn bộ cố định ở bài 4 và 5. Chờ Owner thử trên điện thoại.

[Z def · Giai đoạn 2 · 1.5.0+4034](owner/Z-DEF.md) · Đã kiểm tra vòng chơi 5 bài, nâng cấp, lưu trên máy, ảnh chuẩn và bot cả hai giai đoạn. Sau chỉnh cân bằng, hai bot nhận 252 và 354 linh kiện khi thắng lần đầu hai bài đầu. Bot kém qua từng bài trong tối đa 4 lượt, bot giỏi thắng ngay cả 5 bài. Chờ Owner thử trên điện thoại.

[Chuyển tệp nền · 1.4.1+4032](owner/V1.4.md#chuyển-tệp-nền) · Đã viết dịch vụ chuyển tệp, tự nhận từ Z Desk và tải nhạc từ Z nổi. Đã đạt 424 test Flutter, 105 test Android của app, station giả và lint release thư viện. Chờ Owner thử máy.

[Lịch âm và nhắc theo ngày âm · 1.4.1+4031](owner/V1.4.md#141--lịch-âm-và-nhắc-theo-ngày-âm) · LA-1 đến LA-5 đã kiểm tra kỹ thuật với 420 test Flutter và 38 test Android liên quan. Chờ Owner thử máy.

[Nhắc MoneyFlow và xem hạn trong Việc · 1.4.0+4030](owner/V1.4.md#nhắc-moneyflow-và-xem-hạn-trong-việc) · Đã kiểm tra quét nền, hẹn 09:00 giờ Việt Nam và các dòng hạn chỉ đọc bằng dữ liệu giả. Chờ Owner thử sau khi khởi động lại điện thoại.

[Dọn mã cũ sau Z2](owner/V1.4.md#dọn-mã-cũ-sau-z2) · Đã kiểm tra hướng dẫn đăng nhập Google, tên Z mini, hộp chọn thư mục và màn tất toán. Chờ thử sao lưu nền trên điện thoại.

[Z def · Giai đoạn 1 · 1.4.0+4029](owner/Z-DEF.md) · Thay Giữ Cổng v0.1 bằng một trận bốn đợt. Đã kiểm tra luật, phát lại, ảnh chuẩn và sáu ngưỡng bot. Chờ Owner thử trên điện thoại.

[Khôi phục báo thức và mở khóa](owner/V1.1.md#khôi-phục-báo-thức-và-mở-khóa) · Đã kiểm tra tự động Quick Boot, phím Quay lại, kết quả chấm muộn và [nhắc lặp khi đồng hồ nhảy nhiều năm](owner/V1.4.md#lưu-và-khôi-phục-nhắc-việc). Chờ thử trên điện thoại.

[Z nổi, menu giữ Z và nhạc cục bộ](owner/V1.4.md#z-nổi-menu-giữ-z-và-nhạc-cục-bộ) · Đã kiểm tra tự động thao tác liên tiếp, tự đóng menu, phát tiếp và cài đặt thông báo. Chờ thử độ mượt và vị trí Z trên điện thoại.

[Đọc ngoại tuyến và Mini Chat khi báo thức reo](owner/V1.2.md#đọc-ngoại-tuyến-và-mini-chat-khi-báo-thức-reo) · Đã kiểm tra tự động việc kết thúc phiên đọc khi bộ đọc lỗi và ẩn cửa sổ nổi đến khi tắt chuông cuối. Chờ thử trên điện thoại.

[Nhật ký trong Cài đặt › Nâng cao](owner/V1.4.md#giao-diện-app-mới--1404025) · Đã kiểm tra tự động danh sách 1.000 dòng và cách giữ dữ liệu khi lọc tệp. Chờ thử cuộn và xuất nhật ký gần 256 KB trên điện thoại.

[Hoãn và sửa giờ trên màn Việc](owner/V1.4.md#hoãn-và-sửa-giờ-trên-màn-việc) · Đã kiểm tra tự động từng lượt nhắc lặp, giờ đã hoãn và múi giờ nơi tạo. Chờ thử trên điện thoại.

[Giờ theo buổi và câu phủ định](owner/V1.4.md#giờ-theo-buổi-và-câu-phủ-định) · Đã kiểm tra tự động cách hiểu giờ, sửa giờ trên thẻ, ngày thiếu năm và lệnh phủ định. Chờ thử trên điện thoại.

[Báo thức và nhắc việc khi máy ngủ](owner/V1.1.md#báo-thức-và-nhắc-việc-khi-máy-ngủ) · Đã kiểm tra tự động giới hạn WakeLock, thông báo dự phòng và gợi ý DND. Chờ thử Doze trên Android 12–15 và MIUI.

[Lưu và khôi phục nhắc việc](owner/V1.4.md#lưu-và-khôi-phục-nhắc-việc) · Đã kiểm tra tự động khi tắt thông báo và khi mất thông báo sau khởi động lại hoặc cập nhật app. Chờ thử trên điện thoại.

[Quay lại màn hình Việc](owner/V1.4.md#quay-lại-màn-hình-việc) · Đã kiểm tra tự động việc đọc danh sách khi Android cập nhật nhắc việc. Chờ thử trên điện thoại.

[Đổi nhắc một lần thành nhắc lặp qua chat](owner/V1.4.md#thử-lại-nhắc-lặp-trên-máy) · Đã kiểm tra tự động với giờ có mili giây. Chờ thử trên điện thoại.

[Mở lại Z nổi](owner/V1.4.md#mở-lại-z-nổi) · Đã kiểm tra tự động khi thiếu dữ liệu khởi động và khi gọi hiện Z hai lần. Chờ thử trên điện thoại.

[Mini Chat nổi khi hủy mic](owner/V1.4.md#mini-chat-nổi-khi-hủy-mic) · Đã kiểm tra tự động việc hiện lại chat và giữ nháp khi hủy mic. Chờ thử thao tác chạm trên điện thoại.

[Kết nối app và Z nổi khi mở MoneyFlow](owner/V1.4.md#kết-nối-app-và-z-nổi-khi-mở-moneyflow) · Đã kiểm tra hai chiều bằng Robolectric và Flutter. Chờ thử trên điện thoại.

[Mic Google · V1.4, mốc 4022 và 4024](owner/V1.4.md) · Đã kiểm tra kỹ thuật việc khóa mic tiếng Việt ngoài phiên dịch, hủy, hết giờ và xoay máy. Chờ thử trên điện thoại thật.

[Điều hướng MoneyFlow 1.4.0+4026](owner/V1.4.md) · Đã kiểm tra tự động mở lạnh, Mở app, Quay lại và cách báo thức mở toàn màn hình. Chờ thử trên điện thoại với phiếu đang nhập.

[Sửa khoản vay MoneyFlow 1.4.0+4021](owner/V1.4.md#moneyflow--1404021) · Đã kiểm thử tự động 5 lỗi sau PR #28, gồm cả việc giữ lịch sử giao dịch khi đổi lịch trả nợ. Chờ thử trên điện thoại.

[Z điều phối 1.3.4](owner/Z-DIEU-PHOI.md) · Đã triển khai tối đa ba việc trong một câu và nhắc cá nhân một lần. Chờ thử trên thiết bị thật.

[Hiển thị Z 1.3.3](owner/V1.2.md) · Đã triển khai tự nép cạnh, tạm ẩn và gọi lại. Chờ thử với cử chỉ Android và ứng dụng toàn màn hình trên thiết bị thật.

[MoneyFlow 1.3.2](MONEYFLOW.md) · Đã duyệt tích hợp bốn giai đoạn. Đã kiểm thử tự động việc giữ dấu âm khi sửa giao dịch, ghi sổ trong lúc sao lưu và lấy lại khóa sau khi tác vụ nền bị dừng. Đã kiểm tra lãi kỳ đầu khi sửa ngày bắt đầu tính lãi và khi khôi phục sổ. Đã kiểm thử việc chặn sửa hoặc hủy giao dịch khiến dư nợ âm hoặc âm thêm. Đã kiểm tra [sao lưu Drive và sổ lớn](MONEYFLOW.md#sao-lưu-drive-và-sổ-lớn) với Drive giả và SQLite. Chờ thử trên điện thoại.

**V1.1 đã được Owner duyệt triển khai.** Theo dõi bằng chứng kỹ thuật, giới hạn thiết bị và phần chờ Owner tại checklist V1.1. Các giai đoạn sau tiếp tục chờ duyệt. Mốc hiện trạng là [1.0.0+4011, commit 61c44f3](https://github.com/trungtn87/Ai-PetServe/tree/61c44f309e98d7ac225bbdbea28047769d805668). Số phiên bản bên dưới dùng để tổ chức công việc.

> **Điều quyết định một tính năng có đáng giữ là Owner có muốn tiếp tục dùng nó trên điện thoại của mình hay không.** Z cần giúp làm xong một việc với ít thao tác hơn, nhớ đúng điều được phép nhớ và im lặng đúng lúc.

[Quy tắc AI](../AGENTS.md) · [Phiếu chốt và quyết định](owner/DECISIONS.md) · [Thiết kế hệ thống](owner/SYSTEM.md) · [Giao diện và cử chỉ](owner/UX.md) · [Nghiệm thu](owner/VALIDATION.md)

## 1. Thứ tự Owner đã chọn

Bấm vào phiên bản để mở câu hỏi trước khi code, thiết kế luồng, checklist triển khai, tình huống kiểm thử và cách quay lại. Trong mỗi bản, làm theo thứ tự mã sau khi đã chốt phạm vi một lần. Không xin duyệt từng mục.

| Giai đoạn | Việc đem lại giá trị cho Owner | Mốc bàn giao | Trạng thái |
|---|---|---|---|
| [V1.1 · Ổn định](owner/V1.1.md) | Sửa lịch đúng ý, giữ dữ liệu, giảm chờ, cập nhật được | Kiểm tra chuông, phiên chat, Hub và bản cài trên máy mục tiêu | Đã kiểm thử dịch vụ báo thức khi không có lịch cần reo và so ảnh sáu màn hình trên Windows, Linux. Chờ thử trên máy Owner |
| [V1.2 · Giọng nói](owner/V1.2.md) | Gọi Z, sửa câu nghe sai và gửi ngay từ chat | Nói được khi được cấp quyền, gõ được khi từ chối, không mất nháp | Chờ thử giọng thật trên máy Owner |
| [V1.3 · Trí nhớ](owner/V1.3.md) | Xem, sửa và quên thông tin đã lưu | Đúng dữ kiện, đúng phạm vi, không gửi toàn bộ kho nhớ | Thay bằng nhánh M (M1 + M2 đang làm, M3, M4 sau) |
| [V1.4 · Việc và lịch](owner/V1.4.md) | Ghi nhanh, đặt nhắc, xem lịch và đánh dấu xong | Lệnh gõ phổ biến chạy trên máy, mỗi việc chỉ được nhắc đúng lần | 1.4.0+4020 · Việc và nhắc lặp trên máy · đã kiểm tra kỹ thuật việc đặt lại giờ cũ, nhận diện giờ và số viết bằng chữ, chờ thử trên máy |
| [V1.5 · Chủ động](owner/V1.5.md) | Biết việc kế tiếp, nhận tổng kết đúng lúc | Chủ động theo lựa chọn, không làm phiền hay tác động lịch đã đặt | Chờ V1.4 |
| [V1.6 · Đọc nội dung](owner/V1.6.md) | Dịch hoặc giải thích đúng phần chữ, ảnh đã chọn | Xem trước, hủy được, không gửi phần thừa | Chờ V1.5 |
| [V2.0 · Kết nối](owner/V2.0.md) | Tra cứu từ ứng dụng cá nhân thường dùng | Một luồng hoàn chỉnh từ câu hỏi đến nguồn đã kiểm chứng, tắt được riêng | Chờ V1.6 |

**Chen ngoài thứ tự, Owner đã duyệt (13/12/2026): C1 · AI dự phòng.** Gemini lỗi thì chuyển sang model Gemini dự phòng rồi sang Claude nếu bật; chọn model từ danh sách thay vì gõ tay. Trạng thái: đã merge vào main (14/12/2026), chờ Owner thử bằng khóa thật. Chi tiết ở [phiếu chốt](owner/DECISIONS.md).

**C1 · Bản sửa trên điện thoại.** Gemini quá giờ chỉ chuyển thẳng sang Claude khi còn lượt. Khi Sheet giữ nguyên model, đồng bộ giữ lựa chọn trên máy. Đã kiểm tra bằng dữ liệu giả với `flutter analyze`, 44 ca trong [Claude](../test/claude_fallback_test.dart) và [Gemini](../test/gemini_ai_brain_provider_test.dart), cùng 369 ca toàn bộ ứng dụng. Chờ Owner thử trên điện thoại bằng cách đổi model, đồng bộ lại khi Sheet chưa đổi và kiểm tra model trong Cấu hình AI.

**D1 · Z Desk chạy MCP trên máy tính (14/12/2026).** Phần đầu của nhánh máy tính trong thiết kế: chương trình dòng lệnh trong `desktop/` gọi công cụ chỉ đọc của MCP server qua stdio. Không đụng app điện thoại nên không cản việc thử V1.1, V1.2. Trạng thái: đã merge vào main (14/12/2026), chờ Owner thử với MCP server của mình. Hướng dẫn ở [desktop/README.md](../desktop/README.md).

**R1 · Điều khiển máy tính từ xa (14/12/2026).** Owner duyệt: bật máy bằng Wake-on-LAN qua điện thoại phụ ở nhà, tắt, khởi động lại, cho máy ngủ có hẹn 60 giây và hủy được, mở UltraViewer và gửi ID, mật khẩu về điện thoại (RustDesk dự phòng). Lệnh đi thẳng qua Tailscale, có chữ ký ghép cặp; Drive Hub làm đường dự phòng. Phần máy tính nằm trong `desktop/src/remote/`. Trạng thái: cả phần máy tính và điện thoại đã merge vào main (14/12/2026), chờ Owner thử máy thật.

**[Z Desk 0.6 · ZT-1 đến ZT-6](owner/Z-DESK-TRO-LY.md)** · Đã gộp vào `main`. Chọn AI trên PC, mặc định Antigravity. Tuyển, dạy, giao và duyệt báo cáo từ Máy tính hoặc Telegram riêng. Đã thử trên Linux theo giờ UTC và giờ Việt Nam với AI, bot và điện thoại giả. Chờ xác minh cách ly từng CLI, DPAPI và dùng thử trên Windows, Android thật. Chưa phát hành.

**D2 + D4 · Giao việc cho máy tính (14/12/2026).** Owner duyệt: trong Mini Chat bật nút Máy tính rồi nhắn việc, AI trên máy tính (Gemini, dự phòng Claude) dùng công cụ MCP và nút nguồn để làm, bước ghi hoặc tắt máy chờ Owner bấm Cho chạy. Phần máy tính nằm trong `desktop/src/agent/`, phần điện thoại trong `lib/features/remote_desktop/desk_jobs.dart`. Trạng thái: đã merge vào main (14/12/2026) theo lời Owner, test bằng model, Z Desk và MCP server giả; chờ Owner thử bằng khóa thật và máy thật.

**D2 + D4 · Đổi cấu hình khi `zdesk serve` đang chạy.** [Test hồi quy](../desktop/test/agent.test.ts) với model và MCP giả đã xác nhận việc kế tiếp dùng model mới. Khi có server riêng tư, chỉ Claude nhận việc từ bước đầu, kể cả khi server mở lỗi hoặc Owner từ chối ghi. Thiếu khóa Claude thì việc dừng trước khi gửi cho AI. Chờ Owner thử trên máy.

**D2 + D4 · Chuyển model và Dừng việc.** [Test với model và MCP giả](../desktop/test/agent.test.ts) xác nhận Gemini trả 404 thì chuyển dự phòng, mất mạng thì dừng với 0 lượt Claude. Dừng việc cắt công cụ treo trong dưới 200 ms. Trần 5 phút tính cả lúc mở MCP và loại trừ thời gian chờ duyệt. [Test phản hồi](../desktop/test/agent-wire.test.ts) kiểm tra Claude chỉ trả `thinking` thì báo lỗi và điện thoại nhận `approval: null` ngay sau khi duyệt. Chờ Owner thử trên máy.

**M1 + M2 · Bộ quy tắc và nhật ký chat trên Drive (15/12/2026).** Owner duyệt: thư mục "PetServe Z" trên Google Drive giữ bộ quy tắc (rules/) và nhật ký chat (chats/) của cả điện thoại và Z Desk. Điện thoại đi qua Drive Hub (Apps Script thêm hành động mới), Z Desk đọc và ghi qua Google Drive cho máy tính. Có trang Lịch sử chat trên điện thoại. Nhánh M thay cho V1.3; M3 (Z tự chọn điều đáng nhớ) và M4 (tóm tắt) làm sau. Trạng thái: đang làm trên PR nháp, test bằng dữ liệu giả.

**G1 + G2 · Điện thoại gọi thẳng Google Drive API (15/12/2026).** Owner chọn bỏ Apps Script, duyệt G1 + G2 theo phiếu. G1: đăng nhập Google trong app (chỉ quyền `drive.file`), app tự tạo thư mục "PetServe Z" mới, quy tắc đọc thẳng từ `rules/`, nhật ký chat mỗi phiên một tệp `chats/<tháng>/<phiên>.jsonl`, nút chép dữ liệu cũ từ Apps Script một lần. G2: việc, ghi nhớ và cấu hình AI chuyển sang Google Sheet "PetServe Z dữ liệu" trong thư mục, rồi gỡ Drive Hub. Hướng dẫn cài ở [G1-GOOGLE.md](owner/G1-GOOGLE.md). Trạng thái: G1 ở PR nháp #19, G2 ở PR nháp xếp sau #19, test bằng Drive và Sheets giả. Khi đã đăng nhập Google, thẻ Drive Hub ẩn đi; mã Apps Script trong app chỉ còn dùng để chép dữ liệu cũ hoặc khi đăng xuất Google.

- [x] Chuyển dữ liệu G1 + G2 đã qua [test Apps Script](../apps_script/drive_memory.test.cjs) và [test Sheets](../test/google_sheets_test.dart) với dữ liệu giả. `export_all` chỉ đọc, hạn việc đúng ngày Việt Nam, bảng đã có dữ liệu nhận đủ dòng còn thiếu và lần chạy thứ hai thêm 0 dòng.
- [x] Đã kiểm tra trên [Drive giả](../test/google_drive_test.dart) và [Sheets giả](../test/google_sheets_test.dart). Z tìm lại hoặc tạo mục thay thế khi mất bảng, `rules/` hoặc `chats/`, thử lại sau lỗi 401 và giữ dữ liệu khi khôi phục tiêu đề AiConfig. [MoneyFlow](../test/money_drive_test.dart) đã qua ca truyền tệp chậm và gia hạn khóa trong lúc khôi phục.
- [x] Đã chạy `flutter analyze` và 57 ca Drive, Sheets, nhật ký và SQLite. `petserve.db` đặt thời gian chờ khóa 3 giây trước khi bật WAL. Đóng đồng bộ giữa lúc gửi vẫn trả khóa và giữ tin chưa gửi thành công.
- [ ] Chờ thử trên điện thoại với dữ liệu mẫu. Chưa triển khai Apps Script.

**M2 · Che bí mật trong nhật ký điện thoại và Z Desk.**

- [x] [Bộ mẫu giả dùng chung](../test/fixtures/secret_redaction.json) kiểm tra dấu `[đã ẩn]` và câu thường trên Dart và TypeScript. Đã kiểm tra thêm khóa đã lưu, đổi khóa, lọc lại khi xuất nhật ký điện thoại và lỗi nhiều dòng trên Z Desk.
- [ ] Chờ thử trên máy với dữ liệu giả. Xem và xuất nhật ký điện thoại, hủy bảng chia sẻ rồi kiểm tra dòng khởi động trong `zdesk.log` đã che IP Tailscale.

**M2 + G1 · Đồng bộ nhật ký giữa app và overlay (18/12/2026).**

- [x] Đạt kiểm tra kỹ thuật với [Drive giả](../test/google_drive_test.dart) và [hai isolate dùng chung SQLite](../test/memory_repository_test.dart). Đẩy song song giữ đủ 55 tin trong một tệp, không tạo thêm thư mục tháng. Xóa khi đang tải hoặc ghi không làm phiên xuất hiện lại.
- [ ] Chờ thử trên điện thoại khi mở cả app và overlay, gửi tin rồi xóa phiên trong lúc đồng bộ.

**R2 · Xem và điều khiển app trên trạm (16/12/2026).** Owner duyệt: điện thoại chính xem ảnh màn hình app đang theo dõi trên trạm, chạm lên ảnh, bấm nút theo tên, Làm mới, Mở app. Trạm dùng Trợ năng (Android 11+), chỉ trên app đang theo dõi, chỉ theo lệnh có chữ ký, không gõ chữ, ảnh không lưu và không gửi cho AI. Hướng dẫn ở [R2-SCREEN.md](owner/R2-SCREEN.md). Đã kiểm tra tự động giới hạn cửa sổ, ô nhập, xử lý từng lệnh và ghi lượt xem. Z mini đã build debug. Chờ thử chuyển app, mở khóa và thời gian giữ sáng trên máy trạm.

**R1 và Z1 + Z2 · Giới hạn kết nối Tailscale.** Đã kiểm tra tự động việc chặn IP ngoài dải, xác nhận máy khi quét QR, khóa theo IP nguồn và từ chối lệnh cũ sau khi bật lại trạm. [Chờ thử trên hai điện thoại](owner/Z-MINI.md#kiểm-tra-r1-và-z1--z2).

**N1 · Thông báo từ máy tính (21/12/2026).** Owner duyệt: kênh "Thông báo từ máy tính" để Z Stock, script hay AI trên PC báo sang điện thoại. Phía Z Desk: hàng tin `zdesk.notices.json` (7 ngày, 200 tin), lệnh `zdesk notify`, công cụ AI `desk_notify_phone`, tự báo việc chờ duyệt, xong hoặc lỗi, hai lệnh có chữ ký `notice.list` và `notice.ack`; giới hạn 6 tin một giờ mỗi nguồn, gộp tin trùng 30 phút, yên lặng 22:00–7:00 (tin gấp vẫn đi). Phía điện thoại: lấy tin trong lần hỏi 15 phút của `TransferJob` sẵn có, hai kênh thông báo Android, danh sách "Thông báo từ PC" trong màn Máy tính. Không thêm quyền Android, không thêm việc nền, không tốn phí. Mục tiêu khi Z đóng là nhận trong 15 phút. Android có thể hoãn lịch khi máy ngủ hoặc tiết kiệm pin.

Kiểm tra N1 trên điện thoại trong [PR #86](https://github.com/trungtn87/Ai-PetServe/pull/86)

- [x] Flutter 3.50.3, Dart 3.14.3. `flutter pub get` thành công, `flutter analyze` sạch, 436 test Flutter và 107 test Android JVM của app đều đạt. Có ca gỡ ghép khi đang hỏi tin, bỏ tin quá hạn và lỗi hiển thị thông báo.
- [x] Build APK release 1.4.1+4032, kiểm tra chứng chỉ, cài trên giả lập Android 14. Mở lạnh bằng Intent của thông báo vào đúng danh sách **Thông báo từ PC**.
- [ ] Máy thật đã ghép với Z Desk. Đóng Z, gửi tin thử bằng `zdesk notify`, đo thời gian tới khi nhận, chạm mở danh sách, thử tin gấp, tắt riêng từng kênh và xác nhận không hỏi tin sau khi gỡ ghép.

**Z1 + Z2 · Z mini (16/12/2026).** Owner duyệt tách trạm ở nhà thành app riêng Z mini (thư mục apps/z_mini), dùng chung mã trạm ở packages/petserve_station. Z mini chỉ có phần trạm, tự chạy lại sau khi máy khởi động lại, cùng khóa ký với PetServe Z. Z2 bỏ chế độ trạm khỏi PetServe Z sau khi Owner thử Z mini. Hướng dẫn ở [Z-MINI.md](owner/Z-MINI.md). Trạng thái: PR nháp, chưa thử máy thật.

**Ưu tiên sau ổn định là giọng nói.** Không chen tính năng khác chỉ vì dễ làm. Tiến độ được xác định bằng kết quả dùng được và phản hồi, chưa ấn định ngày phát hành khi chưa rõ thiết bị và phần Owner chọn.

**Chuyển tệp và tải nhạc qua Z Desk.** Đã kiểm tra gửi nhận hai chiều và nhập nhạc trên Android giả lập, cùng lượt tải âm thanh YouTube trên PC. Chờ thử trên điện thoại thật qua Tailscale. [Hướng dẫn sử dụng](owner/DESK-TRANSFER.md).

**Nhạc theo thư mục trên Android.** Trong Nhạc trên máy, chọn thư mục rồi phát tất cả hoặc phát ngẫu nhiên các tệp âm thanh nằm trực tiếp trong đó. Nút gỡ bên cạnh mỗi bài cho phép ẩn bài của thư mục hoặc xóa bản sao đã nhập trong thư viện Z. Đã thử phát, gỡ bài, kiểm tra tệp nguồn và mở lại ứng dụng trên Android 14 giả lập. Chờ thử trên điện thoại thật.

**Tải nhạc vào Music/PetServe và điều khiển qua chat.** Trên Android 10 trở lên, tệp tải từ Z Desk xuất hiện trong bộ nhớ chung. Đã thử gửi tệp âm thanh từ trạm giả lập, đọc trong thư viện Z và kiểm tra tệp còn trên máy sau khi gói ứng dụng đã được gỡ. Đã thử luồng gọi công cụ nhạc với phản hồi AI mô phỏng, lịch sử hội thoại, sở thích đã lưu và trạng thái phát. Chờ thử cách diễn đạt thực tế với AI đã cấu hình trên điện thoại.

**Z Desk · Dấu nháy cong trong đường dẫn Windows.** Hộp chọn thư mục, biểu tượng khay và phần đọc cửa sổ UltraViewer nhận dữ liệu qua biến môi trường. Đã kiểm tra cú pháp trên PowerShell 5.1 và chạy `npm test` trong `desktop/` (105 đạt, 1 bỏ qua trên Windows). Chờ thử chọn và hủy với thư mục có dấu `’`, rê chuột và mở menu khay.

## 2. Chặng đầu tiên nên diễn ra thế nào?

| Thứ tự trong V1.1 | Việc thực hiện | Bằng chứng trước khi chuyển tiếp |
|---|---|---|
| 11-0 | Chụp mốc hiện tại, xác định cách cài, lịch và dữ liệu cần bảo toàn. Chốt cả giai đoạn | Phiếu gồm mục làm, mục hoãn, tiêu chí và quyền được duyệt |
| 11-A, 11-B | Sửa và khôi phục báo thức | T1, T2. Thử cả lịch tắt, máy chưa mở khóa và lịch một lần quá giờ |
| 11-C, 11-D | Chặn hành động cũ, tách bộ nhớ Hub, xử lý ghi lại và ưu tiên | T3, T4. Mô phỏng hai engine và mạng đứt sau ghi |
| 11-E | Đo, giảm thời gian chờ và kiểm tra định kỳ dư thừa | Số liệu trước và sau, luồng phục hồi khi mất sự kiện |
| 11-F | Xác minh APK cài đè và dữ liệu mẫu sau nâng cấp | Cùng định danh, chữ ký tương thích, lịch, chat và tiến độ còn đủ |

Kiểm tra điều kiện chữ ký ngay từ 11-0 nếu cần thử trên bản đang cài. Không tự gỡ bản cũ. Với mục Owner chủ động hoãn, ghi rõ hành vi thay thế và phần còn giới hạn. Chỉ tiến tới giai đoạn sau khi đã xử lý các phụ thuộc liên quan.

## 3. Một lần duyệt cho cả giai đoạn

1. **Chuẩn bị.** Đọc quyết định cũ, mã đang chạy và checklist của đúng phiên bản. Xác định vấn đề Owner muốn giải quyết. Không dùng danh sách tính năng tương lai làm lệnh code.
2. **Hỏi đủ.** Gom điều chưa biết về cách dùng, ngoại lệ, quyền, dữ liệu, chi phí và điều phải giữ. Tự kiểm tra thông tin kỹ thuật trước. Tóm tắt phạm vi dự kiến bằng [phiếu chốt](owner/DECISIONS.md).
3. **Chờ Owner duyệt giai đoạn.** Ghi phiên bản, mã làm và hoãn, tiêu chí, quyền làm việc với GitHub, máy và dịch vụ nếu có. Khi chưa duyệt, chỉ nghiên cứu và thiết kế.
4. **Làm hết phần đã duyệt.** Không ngắt để hỏi lại theo từng mã, commit, lần chạy test hay phiên làm việc. Nếu phát sinh thay đổi phạm vi, trình phần chênh lệch và hệ quả, giữ phần còn lại đang làm.
5. **Bàn giao.** Đối chiếu từng mục với bằng chứng. Để Owner dùng thử. Nếu trải nghiệm chưa đạt, chỉnh theo mục tiêu đã duyệt. Chưa tự mở giai đoạn kế.

## 4. Cách theo dõi mà không phải quản lý nhiều bảng

- Bảng trên là nơi theo dõi trạng thái giai đoạn. Các tệp phiên bản là nơi duy nhất đánh dấu checklist công việc. [Phiếu nghiệm thu](owner/VALIDATION.md) liên kết mã việc, kết quả thật và ca thử.
- Khi bắt đầu, đổi trạng thái thành “Đã duyệt” kèm tham chiếu quyết định đã lược thông tin riêng. Sau đó dùng “Đang làm”, “Chờ thử trên máy”, “Cần chỉnh”, “Owner đã nhận” hoặc “Hoãn”. Không đánh dấu hoàn tất khi chưa thử.
- Chỉ đánh dấu `[x]` cho mục đã có bằng chứng đáp ứng. Mục không được chọn giữ trống và ghi “Hoãn theo quyết định …”. Dùng “Chưa kiểm tra” khi thiếu môi trường. Không công khai dữ liệu cá nhân.
- Đánh giá bằng số thao tác, việc có hoàn tất đúng, số lần bị làm phiền, thời gian chờ và cảm nhận của Owner. Không đặt mục tiêu tăng người dùng, tương tác cộng đồng hoặc tối ưu cho cửa hàng ứng dụng.

## 5. Câu lệnh mở đầu cho AI

> Đọc AGENTS.md, docs/ROADMAP.md, docs/owner/DECISIONS.md và docs/owner/V1.1.md. Đối chiếu mã nguồn mới nhất. Gom các câu hỏi thực sự còn thiếu để chốt toàn bộ V1.1, nêu lựa chọn đề xuất và ảnh hưởng đến cách mình đang dùng. Chưa code. Sau khi mình duyệt cả giai đoạn, làm hết phần đã chốt, chỉ hỏi lại nếu phạm vi thay đổi, kiểm thử và cập nhật checklist bằng kết quả thật.

Đổi tên phiên bản cho những lần tiếp theo. [Kiến trúc cũ](ARCHITECTURE.md) mô tả các mốc nền tảng 0–5. [Tài liệu báo thức](z_alarm.md) mô tả luồng đã có. Đối chiếu lại mã trước khi kết luận một tính năng trong lộ trình đã sẵn sàng.
