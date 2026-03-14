# Fix broken comment line in profile_page.dart
path = r'lib/features/profile/profile_page.dart'
with open(path, 'r', encoding='utf-8') as f:
    s = f.read()
# U+2019 is RIGHT SINGLE QUOTATION MARK (curly apostrophe)
s = s.replace(
    "        // Avatar overlapping + info\u2019        Transform.translate(",
    "        // Avatar overlapping + info\n        Transform.translate("
)
s = s.replace(
    "        // Avatar overlapping + info'        Transform.translate(",
    "        // Avatar overlapping + info\n        Transform.translate("
)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('Done')
