class UploadPriority implements Comparable<UploadPriority> {
  final DateTime date;
  final int bytes;
  final String id;
  const UploadPriority(this.date, this.bytes, this.id);
  @override
  int compareTo(UploadPriority other) {
    if ((bytes > 0) != (other.bytes > 0)) return bytes > 0 ? -1 : 1;
    if (bytes > 0 && bytes != other.bytes) return bytes.compareTo(other.bytes);
    final time = other.date.compareTo(date);
    return time != 0 ? time : id.compareTo(other.id);
  }
}
