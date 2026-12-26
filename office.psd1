# Every name, address and size in the office is set here.
# Kelip Lighting is a made-up company with 20 staff.
# There are no passwords in this file. See scripts\Show-Password.ps1.

@{
    Company = 'Kelip Lighting'
    Domain  = 'kelip.internal'     # .internal is set aside for private networks, so it never clashes with a real website
    ShortName = 'KELIP'            # what Windows shows in front of an account name: KELIP\aisyah.rahman
    Admin   = 'kelipadmin'         # the account that sets up and looks after all three machines
    Folder  = 'C:\SmallOffice'     # downloads, machines and passwords live here, outside this repo

    # Each department gets one group and one shared folder, both with this name.
    Departments = 'Management', 'Sales', 'Design', 'Warehouse', 'Finance'

    # The office network exists only inside VMware. The laptop itself has no address on it.
    Network = @{
        Range  = '10.84.20.0/24'
        Router = '10.84.20.1'
        Id     = '52 4b 45 4c 49 50 20 26-12 25 0a 54 14 00 00 01'   # machines with the same ID share one private network
    }

    Machines = @{
        LX01 = @{
            Address    = '10.84.20.1'
            MemoryMB   = 2048
            Processors = 2
            DiskGB     = 40
            Download   = 'Ubuntu'
        }
        DC01 = @{
            Address    = '10.84.20.10'
            MemoryMB   = 4096
            Processors = 4
            DiskGB     = 60
            Download   = 'WindowsServer'
            Edition       = 'Windows Server 2025 Standard Evaluation (Desktop Experience)'
            EditionNumber = 2          # the disc holds four editions, and this is the second
            VMwareName    = 'windows2022srvNext-64'
        }
        PC01 = @{
            Address    = '10.84.20.101'
            MemoryMB   = 4096
            Processors = 4
            DiskGB     = 80
            Download   = 'Windows11'
            Edition       = 'Windows 11 Enterprise Evaluation'
            EditionNumber = 1
            VMwareName    = 'windows11-64'
        }
    }

    # The exact files this was built with. A fingerprint (SHA-256) changes completely
    # if even one byte of the file is different.
    Downloads = @{
        Ubuntu = @{
            File   = 'ubuntu-26.04-server-cloudimg-amd64.vmdk'
            Bytes  = 811500544
            Sha256 = '58357adcb7a98b2ecab476f4e48acc005ec56fbbfe47391d1a7d0c0b4c538a08'
            Url    = 'https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-amd64.vmdk'
        }
        WindowsServer = @{
            File   = '26100.32230.260111-0550.lt_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso'
            Bytes  = 8152356864
            Sha256 = ''            # Microsoft's trial page gives no fingerprint for this file
            Page   = 'https://www.microsoft.com/en-us/evalcenter/download-windows-server-2025'
        }
        Windows11 = @{
            File   = '26300.9457.260913-1737.26h2_ge_release_svc_refresh_CLIENTENTERPRISEEVAL_OEMRET_x64FRE_en-us.iso'
            Bytes  = 8225329152
            Sha256 = 'bc3f24086ebadc94489066b5ad78089e2cf5c3491e90e790bb81a2b199c10e38'
            Page   = 'https://www.microsoft.com/en-us/evalcenter/download-windows-11-enterprise'
        }
    }
}
