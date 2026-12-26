<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- HTML 4 with a public identifier only, a comment before the root -->
<xsl:output method="html" version="4.0" doctype-public="-//W3C//DTD HTML 4.0 Transitional//EN"/>
<xsl:template match="/">
<xsl:comment> generated </xsl:comment><html><head><xsl:processing-instruction name="a">b</xsl:processing-instruction><title>x</title></head><body><xsl:comment>[if IE]&gt;x&lt;![endif]</xsl:comment><p>x</p></body></html>
</xsl:template>
</xsl:stylesheet>
