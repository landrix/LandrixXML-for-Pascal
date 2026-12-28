<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- in Croatian a combining caron has no weight of its own, so a letter with a caron that is no Croatian one is equal to the letter; before a hyphen compare() of the Croatian collator, which Saxon uses, contradicts its own collation keys, whose order this is -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r><xsl:for-each select="'&#x158;-A', '&#x155;a'"><xsl:sort select="." lang="hr"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></r>
</xsl:template>
</xsl:stylesheet>
