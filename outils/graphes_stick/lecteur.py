from machine import SoftI2C, Pin
import struct
import time

bus = SoftI2C(scl=Pin(48), sda=Pin(47), freq=100000)
assert bus.readfrom_mem(0x68, 0, 1) == bytes([0x24]), 'BMI270 absent'
assert bus.readfrom_mem(0x68, 0x40, 4) == bytes([0xa8, 2, 0xa9, 0]), 'Plages du capteur modifiees'
print('READY')
debut = time.ticks_ms()
while True:
    instant = time.ticks_diff(time.ticks_ms(), debut)
    axes = struct.unpack('<6h', bus.readfrom_mem(0x68, 0x0c, 12))
    print('%d;%d;%d;%d;%d;%d;%d' % ((instant,) + axes))
    time.sleep_ms(10)
