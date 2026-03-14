import os
import re

def main():
    folder = r"c:\Users\user\Desktop\fluxappproje\fluxapp\lib"
    updated_files = 0
    
    for root, _, files in os.walk(folder):
        for file in files:
            if file.endswith(".dart"):
                file_path = os.path.join(root, file)
                with open(file_path, 'r', encoding='utf-8') as f:
                    content = f.read()
                
                # Replace 'user_id': or "user_id": with 'profile_id':
                new_content = re.sub(r"(['\"])user_id\1\s*:", r"'profile_id':", content)
                
                if new_content != content:
                    with open(file_path, 'w', encoding='utf-8') as f:
                        f.write(new_content)
                    print(f"Updated insert/update keys in: {file_path}")
                    updated_files += 1

    print(f"Total files updated: {updated_files}")

if __name__ == '__main__':
    main()
