class PickedParticipantFile {
  final String name;
  final List<int> bytes;

  const PickedParticipantFile({required this.name, required this.bytes});
}

/// Pick a participant list — stub for non-web platforms.
Future<PickedParticipantFile?> pickParticipantListFile() async => null;
