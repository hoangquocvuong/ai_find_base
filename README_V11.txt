AI Find Base iOS 6.0.2 (11) — source Flutter
Dùng cấu hình ký và các giá trị iOS của V10. Nếu build 11 đã dùng, chọn số mới bằng IOS_BUILD_NUMBER.
Không chạy worker-integration cũ. Worker V543 đã triển khai. Không chỉnh VPS hay Android.
Codemagic: giữ thiết lập V10 nếu đang dùng Workflow Editor. Với YAML, ios-compile chỉ kiểm tra biên dịch. Để xuất IPA chọn ios-v11-ipa, cấp nhóm biến basecoc_ios_v11 và cấu hình ký App Store sẵn có cho com.cocbase.aifindbase. Không tự phát hành.
Các biến cần giữ từ môi trường V10:
BASECOC_IOS_GOOGLE_CLIENT_ID
BASECOC_GOOGLE_SERVER_CLIENT_ID
BASECOC_IOS_REWARDED_AD_UNIT
BASECOC_IOS_BANNER_AD_UNIT
Không dùng ID Android. Không gửi khóa ký hoặc mật khẩu.
Mac: sau khi cấu hình ký như V10 và đặt các biến trên, chạy bash BUILD_IOS_V11.sh. Có thể chọn IOS_EXPORT_PLIST riêng nếu profile khác V10.
TestFlight: thử đưa app xuống nền rồi mở lại, quay lại sau chọn ảnh, đăng nhập, quảng cáo, mua thử sandbox. Thử mất mạng rồi bật lại, kiểm tra Try again. Khi WebKit đã mất tiến trình, tải lại trang có thể mất ảnh, không tự chạy lại tìm kiếm. Thử Open Source bài Facebook ở máy có và không có Facebook. Kiểm tra nguồn khác vẫn có hộp sao chép, Copy Base vẫn mở game, quảng cáo và ví không chạy lặp.
