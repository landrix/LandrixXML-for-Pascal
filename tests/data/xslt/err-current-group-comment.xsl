<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a call of current-group() with a comment before its parenthesis: XTSE1060 -->
<xsl:template match="a[current-group (: c :) ()]"><x/></xsl:template>
</xsl:stylesheet>
