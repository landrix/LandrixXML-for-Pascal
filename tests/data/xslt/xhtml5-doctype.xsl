<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- XHTML5: a doctype-public alone still gives <!DOCTYPE html>; text
     that is not white space before the element does not stop it (as
     Saxon); html-version in another decimal form -->
<xsl:output method="xhtml" html-version="+5.0" doctype-public="-//W3C//DTD XHTML 1.0 Strict//EN"
  omit-xml-declaration="yes"/>
<xsl:template match="/">
  <xsl:text>a</xsl:text>
  <html xmlns="http://www.w3.org/1999/xhtml"><body/></html>
</xsl:template>
</xsl:stylesheet>
