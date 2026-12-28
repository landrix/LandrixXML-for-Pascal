<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- a literal lang that is no language code -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r><xsl:for-each select="'b', 'a'"><xsl:sort select="." lang="de_DE"/><xsl:value-of select="."/></xsl:for-each></r>
</xsl:template>
</xsl:stylesheet>
