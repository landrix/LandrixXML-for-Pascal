<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- lang does not make a number comparable with a string -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r><xsl:for-each select="'b', 1"><xsl:sort select="." lang="de"/><xsl:value-of select="."/></xsl:for-each></r>
</xsl:template>
</xsl:stylesheet>
