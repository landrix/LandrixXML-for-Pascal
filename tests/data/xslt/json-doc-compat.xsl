<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- XPath 1.0 compatibility mode: an empty URI gives no resource (the
     empty sequence, false for unparsed-text-available), the options of
     json-doc are the first item -->
<xsl:output method="text"/>
<xsl:template match="/">A<xsl:value-of select="count(json-doc(()))"/> B<xsl:value-of
  select="count(unparsed-text-lines(()))"/> C<xsl:value-of select="count(unparsed-text(()))"/> D<xsl:value-of
  select="json-doc('_json.json', (map{'duplicates':'use-last'}, map{}))?b"/> E<xsl:value-of
  select="unparsed-text-available(())"/> F<xsl:value-of select="count(unparsed-text-lines((), 'utf-8'))"/></xsl:template>
</xsl:stylesheet>
