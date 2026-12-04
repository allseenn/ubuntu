# How to pair bluetooth device in console

## Turn bluetooth on

```
sudo systemctl start bluetooth
```

## Enter to bluetoothctl console

```bash
bluetoothctl
```

### Torn bluetooth adapter on

```bluetoothctl
power on
agent on
```

### Scan on

```bluetoothctl
scan on
```

### Pair device

```bluetoothctl
pair 2E:92:C3:98:4C:64
```

### Make device trusted

```bluetoothctl
trust 2E:92:C3:98:4C:64
```

### Connect device

```bluetoothctl
connect 2E:92:C3:98:4C:64
```

### List paired devices

```bluetoothctl
# paired-devices
devices Paired
```

### Remove paired device

```bluetoothctl
remove 2E:92:C3:98:4C:64
```

## Troubleshooting

### lsusb

Most bluetooth adapters integrated with wifi on laptops have a USB interface. You could check it with command:

```bash
lsusb | grep -i bluetooth
```

```output
Bus 004 Device 003: ID 8087:0032 Intel Corp. AX210 Bluetooth
```

