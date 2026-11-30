<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an EQName in another namespace with the local name current-group is no call of
     fn:current-group(): an unknown function, XPST0017 -->
<xsl:template match="a[Q{urn:x}current-group()]"><x/></xsl:template>
</xsl:stylesheet>
