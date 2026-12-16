import 'dart:io';
import 'dart:typed_data';

import 'zdesk_protocol.dart';

/// Gói Wake-on-LAN: 6 byte 0xFF rồi 16 lần địa chỉ MAC.
Uint8List magicPacket(String mac) {
  if (!isValidMac(mac)) throw FormatException('MAC không hợp lệ: $mac');
  final bytes = normalizeMac(mac).split(':').map((h) => int.parse(h, radix: 16)).toList();
  final packet = Uint8List(102);
  for (var i = 0; i < 6; i++) {
    packet[i] = 0xFF;
  }
  for (var r = 0; r < 16; r++) {
    packet.setRange(6 + r * 6, 12 + r * 6, bytes);
  }
  return packet;
}

abstract interface class WakeSender {
  /// Gửi gói bật máy vào mạng nhà. Trả về số gói đã gửi đi.
  Future<int> send(String mac, String broadcast);
}

/// Gửi gói qua UDP cổng 9 tới địa chỉ broadcast của mạng nhà, lặp 3 lần cho chắc.
class UdpWakeSender implements WakeSender {
  const UdpWakeSender();

  @override
  Future<int> send(String mac, String broadcast) async {
    final packet = magicPacket(mac);
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    var sent = 0;
    try {
      final targets = <InternetAddress>{
        InternetAddress(broadcast),
        InternetAddress('255.255.255.255'),
      };
      for (var round = 0; round < 3; round++) {
        for (final target in targets) {
          if (socket.send(packet, target, 9) > 0) sent++;
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      socket.close();
    }
    return sent;
  }
}
