<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:template match="/">
<xsl:for-each-group select="1, 2" group-by="."><g><xsl:value-of select="exists(function-lookup(QName('http://www.w3.org/2005/xpath-functions', 'current-group'), 0))"/></g></xsl:for-each-group>
</xsl:template>
</xsl:stylesheet>
