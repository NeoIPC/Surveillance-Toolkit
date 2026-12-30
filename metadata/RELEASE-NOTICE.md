**Deploying these packages.** Deploy them with NeoIPC-Tools' `Deploy-NeoIPCMetadata`, a dry run first, as
[`metadata/dist/README.md`](https://github.com/NeoIPC/Surveillance-Toolkit/blob/main/metadata/dist/README.md)
describes. A plain metadata import, through DHIS2's Import/Export app or a `POST` to `/api/metadata`, is no
substitute: in one request, DHIS2 can link an option group set to none of its groups while reporting success;
repeated over an existing instance, the import fails whole from DHIS2 2.42 on; and on an instance in use, it clears
what the package does not carry, such as the program's organisation units and the members of every org-unit group
and user group.
[`docs/metadata-deployment.md`](https://github.com/NeoIPC/Surveillance-Toolkit/blob/main/docs/metadata-deployment.md)
explains why.

**The translations in these packages.** Most of them are machine translations, and only the English text is
authoritative. They include the descriptions of the AWaRe categories, which come from this classification:

The selection and use of essential medicines, 2025: WHO AWaRe (access, watch, reserve) classification of antibiotics
for evaluation and monitoring of use. Geneva: World Health Organization; 2025. <https://doi.org/10.2471/B09489>.
Licence: [CC BY-NC-SA 3.0 IGO](https://creativecommons.org/licenses/by-nc-sa/3.0/igo/).

> This translation was not created by the World Health Organization (WHO). WHO is not responsible for the content or
> accuracy of this translation. The original English edition shall be the binding and authentic edition.
