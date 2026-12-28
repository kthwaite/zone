<img src="Resources/AppIcon.png" width="80" height="80" alt="Zone">

# Zone

A menu bar monitor for macOS 26 and later.

- **Menubar Overview:** GPU, CPU, RAM as three bars
- **Detailed Overview**: Click for charts showing last 5m/1h/24h, network use over time, space on attached disks, and uptime.
- **GPU, CPU, RAM:** a larger chart, key figures, and the twelve programs using the most.

Click a program to see the processes behind it and what each one uses:

- **Apps** list their helpers, such as web content, extensions and graphics.
- **Commands** such as `node` list what each copy is running, the project folder it is in, the programs that
  started it and its arguments.

Charts cover the last 5 minutes, hour or 24 hours. Click the time at the left of the axis to change it. Point
at a chart to read the values at that moment.

## Install

You need Xcode. `make install` builds Zone, copies it to `/Applications` and opens it.

To start Zone when you log in, open it, click the gear and choose **Open at Login**.

If you can't see the bars, your menu bar is full. Hold ⌘ and drag items to rearrange them, or remove some.
Opening Zone again, for example from Spotlight, also shows the details.

## Develop

```sh
make test   # run tests
make run    # build + open without installing
```
