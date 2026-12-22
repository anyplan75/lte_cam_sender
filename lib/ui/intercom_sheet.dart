import 'package:flutter/material.dart';

import '../intercom/intercom_join.dart';
import '../services/intercom_store.dart';

/// 스마트인터컴 입장: 이름·전화번호·비밀번호와 초대 비밀번호가 필요.
class IntercomSheet extends StatefulWidget {
  const IntercomSheet({super.key, required this.initial});
  final IntercomSettings initial;

  @override
  State<IntercomSheet> createState() => _IntercomSheetState();
}

class _IntercomSheetState extends State<IntercomSheet> {
  late IntercomSettings s;
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _password;
  late final TextEditingController _secret;
  late final TextEditingController _url;

  @override
  void initState() {
    super.initState();
    s = IntercomSettings(
      enabled: widget.initial.enabled,
      nickname: widget.initial.nickname,
      phone: widget.initial.phone,
      password: widget.initial.password,
      inviteSecret: widget.initial.inviteSecret,
      affiliation: widget.initial.affiliation,
      signalingUrl: widget.initial.signalingUrl,
      roomId: widget.initial.roomId,
    );
    _name = TextEditingController(text: s.nickname);
    _phone = TextEditingController(text: s.phone);
    _password = TextEditingController(text: s.password);
    _secret = TextEditingController(text: s.inviteSecret);
    _url = TextEditingController(text: s.signalingUrl);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    _secret.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '스마트인터컴',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              '이름·전화번호·비밀번호로 로그인한 뒤 초대 비밀번호로 입장합니다. 같은 비밀번호의 방이 여러 개면 목록에서 고릅니다.',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('켜기', style: TextStyle(color: Colors.white70)),
              subtitle: const Text(
                '영상팀 메시지를 라이브 화면에 띄움',
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
              value: s.enabled,
              activeThumbColor: const Color(0xFF3DD6C6),
              onChanged: (v) => setState(() => s.enabled = v),
            ),
            TextField(
              controller: _name,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: '이름',
                labelStyle: TextStyle(color: Colors.white54),
              ),
            ),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: '전화번호',
                labelStyle: TextStyle(color: Colors.white54),
                hintText: '숫자 10~11자리',
              ),
            ),
            TextField(
              controller: _password,
              obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: '비밀번호',
                labelStyle: TextStyle(color: Colors.white54),
                hintText: '4자 이상',
              ),
            ),
            TextField(
              controller: _secret,
              obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: '초대 비밀번호',
                labelStyle: TextStyle(color: Colors.white54),
                hintText: '4자 이상',
              ),
            ),
            const SizedBox(height: 12),
            const Text('소속 (선택)', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: intercomAffiliations.any((e) => e['id'] == s.affiliation)
                  ? s.affiliation
                  : 'crew-video',
              dropdownColor: const Color(0xFF1C2230),
              style: const TextStyle(color: Colors.white),
              items: [
                for (final o in intercomAffiliations)
                  DropdownMenuItem(value: o['id'], child: Text(o['label']!)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => s.affiliation = v);
              },
            ),
            TextField(
              controller: _url,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: const InputDecoration(
                labelText: '인터컴 서버 (선택)',
                labelStyle: TextStyle(color: Colors.white54),
                hintText: '비우면 기존 인터컴과 같은 서버',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF3DD6C6),
                foregroundColor: Colors.black,
              ),
              onPressed: () {
                s.nickname = _name.text;
                s.phone = _phone.text;
                s.password = _password.text;
                s.inviteSecret = _secret.text;
                s.signalingUrl = _url.text.trim();
                Navigator.pop(context, s);
              },
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    );
  }
}
