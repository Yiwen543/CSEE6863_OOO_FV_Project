int main() {
    volatile int sum = 0; // volatile 强制要求编译器每次必须真实读写内存，不许删代码！
    for(int i = 0; i < 5000; i++) {
        sum += i;
        sum ^= (i & 3);
    }
    return sum;
}
